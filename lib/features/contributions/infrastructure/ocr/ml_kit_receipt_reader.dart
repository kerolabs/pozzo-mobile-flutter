import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:pozzo/features/contributions/domain/contributions.dart';
import 'package:pozzo/features/contributions/infrastructure/ocr/receipt_text_parser.dart';

/// Reads the receipt with ML Kit Text Recognition on the phone, as the Kotlin application does: the image
/// is never uploaded to be read, only the confirmed fields reach the service.
class MlKitReceiptReader implements ReceiptReader {
  const MlKitReceiptReader();

  /// ML Kit runs on Android and iOS; elsewhere the member writes the data of the receipt.
  static bool get isSupported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<ReadReceipt?> read(String imagePath) async {
    if (!isSupported) return null;
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final recognized = await recognizer.processImage(InputImage.fromFilePath(imagePath));
      return ReceiptTextParser.parse(recognized.text);
    } finally {
      await recognizer.close();
    }
  }
}
