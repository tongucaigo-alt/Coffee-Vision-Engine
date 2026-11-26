import 'dart:math';

/// Pick once before any input. nextInt(3) gives each stone equal probability.
class IntuitionRound {
  IntuitionRound({Random? random})
    : star = (random ?? Random.secure()).nextInt(3);
  final int star;
  int? _selected;
  int? get selected => _selected;
  bool select(int index) {
    RangeError.checkValidIndex(index, const [0, 1, 2]);
    if (_selected != null) return false;
    _selected = index;
    return true;
  }
}
