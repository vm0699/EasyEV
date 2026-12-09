typedef J = Map<String, dynamic>;

J asJ(dynamic v) => v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};

extension JX on Map<String, dynamic> {
  double d(String k, [double def = 0]) {
    final v = this[k];
    if (v is num) return v.toDouble();
    return double.tryParse('${v ?? ''}') ?? def;
  }

  int i(String k, [int def = 0]) {
    final v = this[k];
    if (v is num) return v.round();
    return int.tryParse('${v ?? ''}') ?? def;
  }

  String s(String k, [String def = '']) {
    final v = this[k];
    return v == null ? def : '$v';
  }

  bool b(String k) => this[k] == true;
  J m(String k) => asJ(this[k]);
  J? mo(String k) => this[k] is Map ? asJ(this[k]) : null;
  List<J> l(String k) => ((this[k] as List?) ?? const []).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
  List<String> ls(String k) => ((this[k] as List?) ?? const []).map((e) => '$e').toList();
  bool has(String k) => this[k] != null;
}
