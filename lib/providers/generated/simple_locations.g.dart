// GENERATED CODE - DO NOT MODIFY BY HAND

part of '../simple_locations.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(profileLocationGroups)
final profileLocationGroupsProvider = ProfileLocationGroupsFamily._();

final class ProfileLocationGroupsProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, List<String>>>,
          Map<String, List<String>>,
          FutureOr<Map<String, List<String>>>
        >
    with
        $FutureModifier<Map<String, List<String>>>,
        $FutureProvider<Map<String, List<String>>> {
  ProfileLocationGroupsProvider._({
    required ProfileLocationGroupsFamily super.from,
    required int super.argument,
  }) : super(
         retry: _noLocationRetry,
         name: r'profileLocationGroupsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$profileLocationGroupsHash();

  @override
  String toString() {
    return r'profileLocationGroupsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<Map<String, List<String>>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, List<String>>> create(Ref ref) {
    final argument = this.argument as int;
    return profileLocationGroups(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ProfileLocationGroupsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$profileLocationGroupsHash() =>
    r'994f7a51ca932d1a66d965fd5b3cdb053b0007c7';

final class ProfileLocationGroupsFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<Map<String, List<String>>>, int> {
  ProfileLocationGroupsFamily._()
    : super(
        retry: _noLocationRetry,
        name: r'profileLocationGroupsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  ProfileLocationGroupsProvider call(int id) =>
      ProfileLocationGroupsProvider._(argument: id, from: this);

  @override
  String toString() => r'profileLocationGroupsProvider';
}

@ProviderFor(simpleLocationScope)
final simpleLocationScopeProvider = SimpleLocationScopeFamily._();

final class SimpleLocationScopeProvider
    extends $FunctionalProvider<String?, String?, String?>
    with $Provider<String?> {
  SimpleLocationScopeProvider._({
    required SimpleLocationScopeFamily super.from,
    required int super.argument,
  }) : super(
         retry: null,
         name: r'simpleLocationScopeProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$simpleLocationScopeHash();

  @override
  String toString() {
    return r'simpleLocationScopeProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String? create(Ref ref) {
    final argument = this.argument as int;
    return simpleLocationScope(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is SimpleLocationScopeProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$simpleLocationScopeHash() =>
    r'6c69fcd462bc568e17839af557755e2318a9d253';

final class SimpleLocationScopeFamily extends $Family
    with $FunctionalFamilyOverride<String?, int> {
  SimpleLocationScopeFamily._()
    : super(
        retry: null,
        name: r'simpleLocationScopeProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  SimpleLocationScopeProvider call(int id) =>
      SimpleLocationScopeProvider._(argument: id, from: this);

  @override
  String toString() => r'simpleLocationScopeProvider';
}
