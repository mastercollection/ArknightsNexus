#include "text_recognizer_channel.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <cstdint>
#include <cstring>
#include <optional>
#include <utility>
#include <variant>
#include <vector>

#include "text_recognizer.h"

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

// A picture file on the clipboard that is larger than this is not read.
constexpr LONGLONG kMaxFileBytes = 64 * 1024 * 1024;

EncodableValue EncodeWord(const RecognizedWord& word) {
  return EncodableValue(EncodableMap{
      {EncodableValue("text"), EncodableValue(word.text)},
      {EncodableValue("left"), EncodableValue(word.left)},
      {EncodableValue("top"), EncodableValue(word.top)},
      {EncodableValue("width"), EncodableValue(word.width)},
      {EncodableValue("height"), EncodableValue(word.height)},
  });
}

EncodableValue EncodeLines(const std::vector<RecognizedLine>& lines) {
  EncodableList encoded;
  for (const auto& line : lines) {
    EncodableList words;
    for (const auto& word : line) {
      words.push_back(EncodeWord(word));
    }
    encoded.push_back(EncodableValue(std::move(words)));
  }
  return EncodableValue(std::move(encoded));
}

// The argument |name| of |call|; null when it is missing or of another type.
template <typename T>
const T* Argument(const flutter::MethodCall<>& call, const char* name) {
  const auto* arguments = std::get_if<EncodableMap>(call.arguments());
  if (arguments == nullptr) {
    return nullptr;
  }
  const auto entry = arguments->find(EncodableValue(name));
  return entry == arguments->end() ? nullptr : std::get_if<T>(&entry->second);
}

// The bytes the open clipboard has in |format|; empty when it has none.
std::vector<uint8_t> ClipboardBytes(UINT format) {
  std::vector<uint8_t> bytes;
  const HANDLE handle = ::GetClipboardData(format);
  if (handle == nullptr) {
    return bytes;
  }
  if (const void* data = ::GlobalLock(handle)) {
    const auto* begin = static_cast<const uint8_t*>(data);
    bytes.assign(begin, begin + ::GlobalSize(handle));
    ::GlobalUnlock(handle);
  }
  return bytes;
}

// |dib| (a header, its colours and the pixels) as the bytes of a .bmp file.
std::vector<uint8_t> BitmapFile(const std::vector<uint8_t>& dib) {
  BITMAPINFOHEADER info{};
  if (dib.size() < sizeof(info)) {
    return {};
  }
  std::memcpy(&info, dib.data(), sizeof(info));
  size_t colours = info.biClrUsed;
  if (colours == 0 && info.biBitCount <= 8) {
    colours = size_t{1} << info.biBitCount;
  }
  // Newer headers hold the three masks themselves.
  const size_t masks =
      info.biSize == sizeof(info) && info.biCompression == BI_BITFIELDS
          ? 3 * sizeof(DWORD)
          : 0;
  const size_t pixels = info.biSize + masks + colours * sizeof(RGBQUAD);
  if (info.biSize < sizeof(info) || pixels >= dib.size()) {
    return {};
  }

  BITMAPFILEHEADER header{};
  header.bfType = 0x4D42;  // "BM"
  header.bfSize = static_cast<DWORD>(sizeof(header) + dib.size());
  header.bfOffBits = static_cast<DWORD>(sizeof(header) + pixels);
  std::vector<uint8_t> file(sizeof(header) + dib.size());
  std::memcpy(file.data(), &header, sizeof(header));
  std::memcpy(file.data() + sizeof(header), dib.data(), dib.size());
  return file;
}

std::vector<uint8_t> FileBytes(const std::wstring& path) {
  std::vector<uint8_t> bytes;
  const HANDLE file =
      ::CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr,
                    OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return bytes;
  }
  LARGE_INTEGER size{};
  if (::GetFileSizeEx(file, &size) && size.QuadPart > 0 &&
      size.QuadPart <= kMaxFileBytes) {
    bytes.resize(static_cast<size_t>(size.QuadPart));
    DWORD read = 0;
    if (!::ReadFile(file, bytes.data(), static_cast<DWORD>(bytes.size()), &read,
                    nullptr) ||
        read != bytes.size()) {
      bytes.clear();
    }
  }
  ::CloseHandle(file);
  return bytes;
}

// The path of the one file the open clipboard holds, as after copying it in
// the Explorer; empty when it holds none or several.
std::wstring ClipboardFile() {
  const HANDLE handle = ::GetClipboardData(CF_HDROP);
  if (handle == nullptr) {
    return {};
  }
  const auto drop = static_cast<HDROP>(handle);
  if (::DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0) != 1) {
    return {};
  }
  std::wstring path(::DragQueryFileW(drop, 0, nullptr, 0), L'\0');
  // The buffer has room for the terminating zero as well.
  ::DragQueryFileW(drop, 0, path.data(), static_cast<UINT>(path.size() + 1));
  return path;
}

// The picture on the clipboard as the bytes of a file, empty when there is
// none; no value while another program keeps the clipboard open.
std::optional<std::vector<uint8_t>> ClipboardImage(HWND window) {
  bool open = false;
  for (int attempt = 0; attempt < 5 && !open; ++attempt) {
    if (attempt > 0) {
      ::Sleep(20);
    }
    open = ::OpenClipboard(window) != 0;
  }
  if (!open) {
    return std::nullopt;
  }
  std::vector<uint8_t> image =
      ClipboardBytes(::RegisterClipboardFormatW(L"PNG"));
  if (image.empty()) {
    image = BitmapFile(ClipboardBytes(CF_DIB));
  }
  std::wstring path;
  if (image.empty()) {
    path = ClipboardFile();
  }
  ::CloseClipboard();
  if (!path.empty()) {
    image = FileBytes(path);
  }
  return image;
}

}  // namespace

TextRecognizerChannel::TextRecognizerChannel(
    flutter::BinaryMessenger* messenger, HWND window)
    : window_(window),
      channel_(messenger, "arknights_nexus/text_recognizer",
               &flutter::StandardMethodCodec::GetInstance()) {
  channel_.SetMethodCallHandler(
      [this](const auto& call, auto result) {
        HandleCall(call, std::move(result));
      });
}

TextRecognizerChannel::~TextRecognizerChannel() {
  channel_.SetMethodCallHandler(nullptr);
  {
    std::lock_guard<std::mutex> lock(mutex_);
    stopping_ = true;
  }
  waiting_changed_.notify_one();
  if (worker_.joinable()) {
    worker_.join();
  }
  DeliverResults();
  for (const auto& task : waiting_) {
    task->result->Error("failed", "The window was closed.");
  }
}

void TextRecognizerChannel::HandleCall(
    const flutter::MethodCall<>& call,
    std::unique_ptr<flutter::MethodResult<>> result) {
  const std::string& method = call.method_name();
  if (method == "languages") {
    Enqueue(
        [] {
          EncodableList tags;
          for (const auto& tag : RecognizerLanguages()) {
            tags.push_back(EncodableValue(tag));
          }
          return Reply{EncodableValue(std::move(tags)), {}, {}};
        },
        std::move(result));
  } else if (method == "read") {
    const auto* image = Argument<std::vector<uint8_t>>(call, "image");
    const auto* language = Argument<std::string>(call, "language");
    if (image == nullptr || language == nullptr) {
      result->Error("arguments", "read needs an image and a language.");
      return;
    }
    Enqueue(
        [image = *image, language = *language] {
          RecognizedText text = RecognizeText(image, language);
          return Reply{EncodeLines(text.lines), std::move(text.error),
                       std::move(text.message)};
        },
        std::move(result));
  } else if (method == "clipboardImage") {
    auto image = ClipboardImage(window_);
    if (!image) {
      result->Error("clipboard", "Another program is using the clipboard.");
    } else if (image->empty()) {
      result->Success();
    } else {
      result->Success(EncodableValue(std::move(*image)));
    }
  } else {
    result->NotImplemented();
  }
}

void TextRecognizerChannel::Enqueue(
    std::function<Reply()> work,
    std::unique_ptr<flutter::MethodResult<>> result) {
  auto task = std::make_unique<Task>();
  task->work = std::move(work);
  task->result = std::move(result);
  {
    std::lock_guard<std::mutex> lock(mutex_);
    waiting_.push_back(std::move(task));
  }
  if (!worker_.joinable()) {
    worker_ = std::thread([this] { Work(); });
  }
  waiting_changed_.notify_one();
}

void TextRecognizerChannel::Work() {
  const bool ready = InitializeRecognizerThread();
  std::unique_lock<std::mutex> lock(mutex_);
  while (true) {
    waiting_changed_.wait(lock,
                          [this] { return stopping_ || !waiting_.empty(); });
    if (stopping_) {
      return;
    }
    std::unique_ptr<Task> task = std::move(waiting_.front());
    waiting_.pop_front();
    lock.unlock();
    task->reply = ready ? task->work()
                        : Reply{{}, "failed", "No Windows Runtime."};
    lock.lock();
    done_.push_back(std::move(task));
    ::PostMessage(window_, kResultsMessage, 0, 0);
  }
}

void TextRecognizerChannel::DeliverResults() {
  std::deque<std::unique_ptr<Task>> done;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    done.swap(done_);
  }
  for (const auto& task : done) {
    if (task->reply.error.empty()) {
      task->result->Success(task->reply.value);
    } else {
      task->result->Error(task->reply.error, task->reply.message);
    }
  }
}
