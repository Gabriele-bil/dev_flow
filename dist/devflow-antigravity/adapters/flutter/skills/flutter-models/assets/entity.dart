import 'package:freezed_annotation/freezed_annotation.dart';

part '__name__.freezed.dart';

@freezed
abstract class __Name__ with _$__Name__ {
  const factory __Name__({
    required String id,
    required String name,
  }) = ___Name__;

  factory __Name__.mock() => const __Name__(
        id: 'mock-__name__-1',
        name: 'Sample __Name__',
      );
}
