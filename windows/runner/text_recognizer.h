#ifndef RUNNER_TEXT_RECOGNIZER_H_
#define RUNNER_TEXT_RECOGNIZER_H_

#include <cstdint>
#include <string>
#include <vector>

// Reads text from pictures with the recognizer of Windows
// (Windows.Media.Ocr).
//
// This is a library of its own because the C++/WinRT headers need C++
// exceptions, which the runner is built without. No exception leaves it. The
// functions block, and must be called on a thread that is not the platform
// thread.

// A word and its place in the picture, in the picture's own pixels.
struct RecognizedWord {
  std::string text;
  double left = 0;
  double top = 0;
  double width = 0;
  double height = 0;
};

// The words of one line, from left to right.
using RecognizedLine = std::vector<RecognizedWord>;

struct RecognizedText {
  // Empty when the picture was read. "language" when Windows has no
  // recognition for the language, "image" when the bytes are no picture it can
  // decode, "failed" for everything else.
  std::string error;
  std::string message;
  // A picture is read in several sizes, so a line can be in here several times,
  // read differently each time.
  std::vector<RecognizedLine> lines;
};

// Must be called once by a thread before the functions below. False when the
// thread cannot use the Windows Runtime.
bool InitializeRecognizerThread();

// The BCP 47 tags of the languages Windows can read; empty when there are none
// or when the recognizer is missing.
std::vector<std::string> RecognizerLanguages();

// Reads |image|, the bytes of an encoded picture file, in |language|, one of
// the tags of RecognizerLanguages().
RecognizedText RecognizeText(const std::vector<uint8_t>& image,
                             const std::string& language);

#endif  // RUNNER_TEXT_RECOGNIZER_H_
