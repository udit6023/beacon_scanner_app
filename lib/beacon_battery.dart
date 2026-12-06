/// The InPlay manufacturer payload starts with a voltage byte in 1/32 V.
/// The percentage is the same voltage estimate used by BeaconInventory.
int? batteryPercentFromManufacturerHex(Object? value) {
  if (value is! String ||
      value.length < 14 ||
      value.length.isOdd ||
      !RegExp(r'^[0-9a-fA-F]+$').hasMatch(value)) {
    return null;
  }
  final voltage = int.parse(value.substring(0, 2), radix: 16) / 32;
  if (voltage < 1.8 || voltage > 3.6) return null;
  return ((voltage - 2.0) * 100).round().clamp(0, 100);
}
