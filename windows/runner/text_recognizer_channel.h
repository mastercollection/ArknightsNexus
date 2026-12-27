#ifndef RUNNER_TEXT_RECOGNIZER_CHANNEL_H_
#define RUNNER_TEXT_RECOGNIZER_CHANNEL_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <condition_variable>
#include <deque>
#include <functional>
#include <memory>
#include <mutex>
#include <string>
#include <thread>

// The method channel "arknights_nexus/text_recognizer":
//
//   languages                 -> list of language tags Windows can read
//   read {image, language}    -> list of lines, each a list of words
//                                {text, left, top, width, height}
//   clipboardImage            -> bytes of an encoded picture, or null
//
// The recognizer works on a thread of its own. Its results come back to the
// platform thread through |kResultsMessage|, posted to the window, whose
// message handler calls DeliverResults().
class TextRecognizerChannel {
 public:
  static constexpr UINT kResultsMessage = WM_APP + 1;

  TextRecognizerChannel(flutter::BinaryMessenger* messenger, HWND window);

  // Waits for the picture that is being read.
  ~TextRecognizerChannel();

  TextRecognizerChannel(const TextRecognizerChannel&) = delete;
  TextRecognizerChannel& operator=(const TextRecognizerChannel&) = delete;

  // Answers the calls whose work is done. Platform thread only.
  void DeliverResults();

 private:
  // An answer to a call; an error when |error| is not empty.
  struct Reply {
    flutter::EncodableValue value;
    std::string error;
    std::string message;
  };

  struct Task {
    std::function<Reply()> work;
    std::unique_ptr<flutter::MethodResult<>> result;
    Reply reply;
  };

  void HandleCall(const flutter::MethodCall<>& call,
                  std::unique_ptr<flutter::MethodResult<>> result);
  void Enqueue(std::function<Reply()> work,
               std::unique_ptr<flutter::MethodResult<>> result);
  void Work();

  const HWND window_;
  flutter::MethodChannel<> channel_;

  // Guards the fields below, which both threads use.
  std::mutex mutex_;
  std::condition_variable waiting_changed_;
  std::deque<std::unique_ptr<Task>> waiting_;
  std::deque<std::unique_ptr<Task>> done_;
  bool stopping_ = false;

  // Started by the first call that needs it.
  std::thread worker_;
};

#endif  // RUNNER_TEXT_RECOGNIZER_CHANNEL_H_
