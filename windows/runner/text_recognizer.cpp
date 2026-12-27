#include "text_recognizer.h"

#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Globalization.h>
#include <winrt/Windows.Graphics.Imaging.h>
#include <winrt/Windows.Media.Ocr.h>
#include <winrt/Windows.Storage.Streams.h>

#include <algorithm>
#include <cmath>

namespace {

namespace imaging = winrt::Windows::Graphics::Imaging;
namespace ocr = winrt::Windows::Media::Ocr;
namespace streams = winrt::Windows::Storage::Streams;

// The recognizer misses short words, and which ones depends on their size. So a
// picture is read in these sizes, and what it finds in each counts. With drawn
// screens of all Korean recruitment tags one size gave 88 of 100 tags, the
// three together 96.
constexpr double kSizes[] = {1, 0.75, 1.5};

RecognizedText Failure(const char* error, const std::string& message) {
  RecognizedText result;
  result.error = error;
  result.message = message;
  return result;
}

imaging::BitmapDecoder Decode(const std::vector<uint8_t>& image) {
  streams::InMemoryRandomAccessStream stream;
  streams::DataWriter writer(stream);
  writer.WriteBytes(winrt::array_view<const uint8_t>(
      image.data(), image.data() + image.size()));
  writer.StoreAsync().get();
  writer.DetachStream();
  stream.Seek(0);
  return imaging::BitmapDecoder::CreateAsync(stream).get();
}

// The picture of |decoder| in |scale| times its size.
imaging::SoftwareBitmap Pixels(const imaging::BitmapDecoder& decoder,
                               double scale) {
  imaging::BitmapTransform transform;
  if (scale != 1) {
    const auto scaled = [scale](uint32_t length) {
      return std::max(1u, static_cast<uint32_t>(std::floor(length * scale)));
    };
    transform.ScaledWidth(scaled(decoder.PixelWidth()));
    transform.ScaledHeight(scaled(decoder.PixelHeight()));
    transform.InterpolationMode(imaging::BitmapInterpolationMode::Fant);
  }
  return decoder
      .GetSoftwareBitmapAsync(
          imaging::BitmapPixelFormat::Bgra8,
          imaging::BitmapAlphaMode::Premultiplied, transform,
          imaging::ExifOrientationMode::RespectExifOrientation,
          imaging::ColorManagementMode::DoNotColorManage)
      .get();
}

// How many times as large as the file's the picture of |decoder| is read. The
// recognizer refuses pictures above its limit: they are scaled down to it, and
// not read in a larger size.
std::vector<double> Scales(const imaging::BitmapDecoder& decoder) {
  const uint32_t longest =
      std::max({1u, decoder.PixelWidth(), decoder.PixelHeight()});
  const uint32_t limit = ocr::OcrEngine::MaxImageDimension();
  const double largest = static_cast<double>(limit) / longest;
  std::vector<double> scales;
  for (const double part : kSizes) {
    const double scale = std::min(1.0, largest) * part;
    if (part <= 1 || scale <= largest) {
      scales.push_back(scale);
    }
  }
  return scales;
}

RecognizedLine Words(const ocr::OcrLine& line, double scale) {
  RecognizedLine words;
  for (const auto& word : line.Words()) {
    const auto box = word.BoundingRect();
    RecognizedWord entry;
    entry.text = winrt::to_string(word.Text());
    entry.left = box.X / scale;
    entry.top = box.Y / scale;
    entry.width = box.Width / scale;
    entry.height = box.Height / scale;
    words.push_back(std::move(entry));
  }
  return words;
}

}  // namespace

bool InitializeRecognizerThread() {
  try {
    winrt::init_apartment(winrt::apartment_type::multi_threaded);
    return true;
  } catch (...) {
    return false;
  }
}

std::vector<std::string> RecognizerLanguages() {
  std::vector<std::string> tags;
  try {
    for (const auto& language : ocr::OcrEngine::AvailableRecognizerLanguages()) {
      tags.push_back(winrt::to_string(language.LanguageTag()));
    }
  } catch (...) {
    // An edition of Windows without the recognizer reads no language.
    tags.clear();
  }
  return tags;
}

RecognizedText RecognizeText(const std::vector<uint8_t>& image,
                             const std::string& language) {
  try {
    const winrt::hstring tag = winrt::to_hstring(language);
    if (!winrt::Windows::Globalization::Language::IsWellFormed(tag)) {
      return Failure("language", language);
    }
    const auto engine = ocr::OcrEngine::TryCreateFromLanguage(
        winrt::Windows::Globalization::Language(tag));
    if (!engine) {
      return Failure("language", language);
    }

    imaging::BitmapDecoder decoder{nullptr};
    std::vector<double> scales;
    try {
      decoder = Decode(image);
      scales = Scales(decoder);
    } catch (const winrt::hresult_error& error) {
      return Failure("image", winrt::to_string(error.message()));
    }

    RecognizedText result;
    for (const double scale : scales) {
      imaging::SoftwareBitmap bitmap{nullptr};
      try {
        bitmap = Pixels(decoder, scale);
      } catch (const winrt::hresult_error& error) {
        return Failure("image", winrt::to_string(error.message()));
      }
      const auto read = engine.RecognizeAsync(bitmap).get();
      for (const auto& line : read.Lines()) {
        result.lines.push_back(Words(line, scale));
      }
    }
    return result;
  } catch (const winrt::hresult_error& error) {
    return Failure("failed", winrt::to_string(error.message()));
  } catch (...) {
    return Failure("failed", "");
  }
}
