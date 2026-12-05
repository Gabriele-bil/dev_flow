import 'package:riverpod_annotation/riverpod_annotation.dart';

part '__name___notifier.g.dart';

@riverpod
class __Name__Notifier extends _$__Name__Notifier {
  @override
  FutureOr<List<__Name__>> build() async {
    final repo = ref.watch(__name__RepositoryProvider);
    final result = await repo.list();
    return switch (result) {
      Ok(:final value) => value,
      Err(:final failure) => throw failure,
    };
  }

  Future<void> create(String name) async {
    final repo = ref.read(__name__RepositoryProvider);
    await repo.create(name);
    if (!ref.mounted) return;
    ref.invalidateSelf();
  }
}
