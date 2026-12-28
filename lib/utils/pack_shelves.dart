/// Kitapları sırasını bozmadan raflara yerleştirir. Her raf, o raftaki
/// öğelerin sıra numaralarını taşır. Tek başına sığmayan öğe kendi rafını alır.
List<List<int>> packShelves(
  List<double> widths, {
  required double maxWidth,
  double gap = 0,
}) {
  final shelves = <List<int>>[];
  var used = 0.0;
  for (var i = 0; i < widths.length; i++) {
    final needed = shelves.isEmpty || shelves.last.isEmpty
        ? widths[i]
        : used + gap + widths[i];
    if (shelves.isEmpty || needed > maxWidth) {
      shelves.add([i]);
      used = widths[i];
    } else {
      shelves.last.add(i);
      used = needed;
    }
  }
  return shelves;
}
