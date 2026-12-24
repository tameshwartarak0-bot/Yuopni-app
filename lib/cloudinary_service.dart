import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:image_picker/image_picker.dart';

class CloudinaryService {
  static const String cloudName = "tfqywhyb";
  static const String uploadPreset = "yuopni_upload";

  // Purana wala, jaisa tha waisa hi
  static Future<String?> pickAndUpload() async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);
    if (image == null) return null;
    return uploadFile(image.path);
  }

  // Naya wala, CreateSheet ke liye
  static Future<String?> uploadFile(String path, {bool isVideo = false}) async {
    try {
      final type = isVideo ? 'video' : 'image';
      var url = Uri.parse("https://api.cloudinary.com/v1_1/$cloudName/$type/upload");
      var request = http.MultipartRequest("POST", url);
      request.fields['upload_preset'] = uploadPreset;
      request.files.add(await http.MultipartFile.fromPath('file', path));

      var response = await request.send();
      var resBody = await response.stream.bytesToString();
      var data = json.decode(resBody);

      return data['secure_url'];
    } catch (e) {
      return null;
    }
  }
}