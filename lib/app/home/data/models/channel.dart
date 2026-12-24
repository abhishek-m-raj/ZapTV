import 'package:zaptv/app/home/domain/entities/channel.dart';

class Channel {
  final String id;
  final String name;
  final String image;
  final String group;
  final String streamUrl;
  final String? licenseType;
  final String? licenseKey;

  const Channel({
    required this.id,
    required this.name,
    required this.image,
    required this.group,
    required this.streamUrl,
    this.licenseType,
    this.licenseKey,
  });

  factory Channel.fromJson(Map<String, dynamic> json) {
    return Channel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      image: json['image']?.toString() ?? '',
      group: json['group']?.toString() ?? 'JioTV',
      streamUrl: json['streamUrl']?.toString() ?? '',
      licenseType: json['licenseType']?.toString(),
      licenseKey: json['licenseKey']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'image': image,
    'group': group,
    'streamUrl': streamUrl,
    if (licenseType != null) 'licenseType': licenseType,
    if (licenseKey != null) 'licenseKey': licenseKey,
  };

  ChannelEntity toEntity() {
    return ChannelEntity(
      id: id,
      name: name,
      image: image,
      group: group,
      streamUrl: streamUrl,
      licenseType: licenseType,
      licenseKey: licenseKey,
    );
  }
}