// To parse this JSON data, do
//
//     final sliderResponse = sliderResponseFromJson(jsonString);
//https://app.quicktype.io/
import 'dart:convert';

SliderResponse sliderResponseFromJson(String str) => SliderResponse.fromJson(json.decode(str));

String sliderResponseToJson(SliderResponse data) => json.encode(data.toJson());

class SliderResponse {
  SliderResponse({
    this.sliders,
    this.success,
    this.status,
    this.videoUrl,
  });

  List<AIZSlider>? sliders;
  bool? success;
  int? status;
  final String? videoUrl;

  factory SliderResponse.fromJson(Map<String, dynamic> json) => SliderResponse(
    sliders: List<AIZSlider>.from(json["data"].map((x) => AIZSlider.fromJson(x))),
    success: json["success"],
    status: json["status"],
    videoUrl: json['video_url']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    "data": List<dynamic>.from(sliders!.map((x) => x.toJson())),
    "success": success,
    "status": status,
    if (videoUrl != null) 'video_url': videoUrl,
  };
}

class AIZSlider {
  AIZSlider({
    this.photo,
    this.url,
    this.video_url,
  });

  String? photo;
  String? url;
  String? video_url;

  factory AIZSlider.fromJson(Map<String, dynamic> json) {
    final videoUrl = json["video_url"] ?? json["video_link"];
    return AIZSlider(
      photo: json["photo"],
      url: json["url"],
      video_url: videoUrl?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    "photo": photo,
    "url": url,
    "video_url": video_url,
  };
}
