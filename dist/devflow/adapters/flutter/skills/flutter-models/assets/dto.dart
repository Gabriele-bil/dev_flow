import 'package:freezed_annotation/freezed_annotation.dart';

part '__name___dto.freezed.dart';
part '__name___dto.g.dart';

@freezed
abstract class __Name__Dto with _$__Name__Dto {
  @JsonSerializable(fieldRename: FieldRename.snake)
  const factory __Name__Dto({
    required String id,
    required String name,
  }) = ___Name__Dto;

  factory __Name__Dto.fromJson(Map<String, dynamic> json) =>
      _$__Name__DtoFromJson(json);
}
