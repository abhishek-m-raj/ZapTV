import 'android_abi_stub.dart'
    if (dart.library.io) 'android_abi_io.dart'
    as abi_impl;

class AndroidAbi {
  static String? get fieldName => abi_impl.AndroidAbiImpl.fieldName;
}
