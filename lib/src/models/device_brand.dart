/// OEM brand families relevant to notification reliability guidance.
///
/// Detection is substring-based over the platform-reported brand and
/// manufacturer strings (see [detectDeviceBrand]); the raw strings stay
/// available on the capability snapshot so guidance can stay honest when
/// detection falls back to [DeviceBrand.other].
enum DeviceBrand {
  /// Xiaomi, Redmi, and Poco devices (MIUI/HyperOS).
  xiaomi,

  /// Huawei devices (EMUI/HarmonyOS).
  huawei,

  /// Honor devices (MagicOS, inherits the Huawei launch system).
  honor,

  /// Samsung devices (One UI).
  samsung,

  /// Oppo devices (ColorOS).
  oppo,

  /// Realme devices (Realme UI, shares the ColorOS base).
  realme,

  /// Vivo devices (Funtouch OS).
  vivo,

  /// OnePlus devices (OxygenOS). Detected separately from Oppo/Realme
  /// because OnePlus has no reliable autostart component to open.
  oneplus,

  /// Transsion devices: Infinix (XOS), Tecno (HiOS), and iTel.
  transsion,

  /// Nokia / HMD devices (near-stock Android).
  nokia,

  /// Google Pixel devices (stock Android).
  google,

  /// Anything else, or detection input that matched nothing.
  other,
}

/// Maps platform brand/manufacturer strings to a [DeviceBrand].
///
/// Both strings are normalized to lowercase and checked together (they can
/// differ on real devices). Matching is substring-based, in this order:
/// `oneplus`; `samsung`; `xiaomi`/`redmi`/`poco`; `huawei`; `honor`;
/// `realme`; `oppo`; `vivo`/`iqoo`; `tecno`/`infinix`/`itel`; `nokia`/`hmd`;
/// `google`. Anything else returns [DeviceBrand.other].
DeviceBrand detectDeviceBrand({String? brand, String? manufacturer}) {
  final haystack = '${brand ?? ''} ${manufacturer ?? ''}'.toLowerCase();
  if (haystack.contains('oneplus')) {
    return DeviceBrand.oneplus;
  }
  if (haystack.contains('samsung')) {
    return DeviceBrand.samsung;
  }
  if (haystack.contains('xiaomi') ||
      haystack.contains('redmi') ||
      haystack.contains('poco')) {
    return DeviceBrand.xiaomi;
  }
  if (haystack.contains('huawei')) {
    return DeviceBrand.huawei;
  }
  if (haystack.contains('honor')) {
    return DeviceBrand.honor;
  }
  if (haystack.contains('realme')) {
    return DeviceBrand.realme;
  }
  if (haystack.contains('oppo')) {
    return DeviceBrand.oppo;
  }
  if (haystack.contains('vivo') || haystack.contains('iqoo')) {
    return DeviceBrand.vivo;
  }
  if (haystack.contains('tecno') ||
      haystack.contains('infinix') ||
      haystack.contains('itel')) {
    return DeviceBrand.transsion;
  }
  if (haystack.contains('nokia') || haystack.contains('hmd')) {
    return DeviceBrand.nokia;
  }
  if (haystack.contains('google')) {
    return DeviceBrand.google;
  }
  return DeviceBrand.other;
}
