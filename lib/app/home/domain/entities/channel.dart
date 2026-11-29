import 'package:equatable/equatable.dart';

class ChannelEntity extends Equatable {
  final int number;
  final String id;
  final String name;
  final String image;
  final String group;
  final String streamUrl;
  final String? licenseType;
  final String? licenseKey;

  const ChannelEntity({
    this.number = 0,
    required this.id,
    required this.name,
    required this.image,
    required this.group,
    required this.streamUrl,
    this.licenseType,
    this.licenseKey,
  });

  ChannelEntity copyWith({
    int? number,
    String? id,
    String? name,
    String? image,
    String? group,
    String? streamUrl,
    String? licenseType,
    String? licenseKey,
  }) {
    return ChannelEntity(
      number: number ?? this.number,
      id: id ?? this.id,
      name: name ?? this.name,
      image: image ?? this.image,
      group: group ?? this.group,
      streamUrl: streamUrl ?? this.streamUrl,
      licenseType: licenseType ?? this.licenseType,
      licenseKey: licenseKey ?? this.licenseKey,
    );
  }

  @override
  List<Object?> get props => [
    number,
    id,
    name,
    image,
    group,
    streamUrl,
    licenseType,
    licenseKey,
  ];
}
