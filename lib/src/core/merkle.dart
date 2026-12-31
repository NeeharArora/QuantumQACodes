import 'dart:typed_data';

import 'bytes.dart';

/// The hash tree over a batch, in the shape of RFC 6962. Built level by level:
/// neighbors are joined, and a last one without a neighbor moves up unchanged.
class MerkleTree {
  MerkleTree(List<Uint8List> leaves) : _levels = [leaves] {
    if (leaves.isEmpty) throw ArgumentError('A batch needs an item');
    while (_levels.last.length > 1) {
      final below = _levels.last;
      _levels.add([
        for (var i = 0; i < below.length; i += 2)
          i + 1 < below.length ? _node(below[i], below[i + 1]) : below[i],
      ]);
    }
  }
  final List<List<Uint8List>> _levels;

  Uint8List get root => _levels.last.single;

  List<Uint8List> proof(int index) {
    final proof = <Uint8List>[];
    for (final level in _levels) {
      final neighbor = index ^ 1;
      if (neighbor < level.length) proof.add(level[neighbor]);
      index >>= 1;
    }
    return proof;
  }
}

Uint8List merkleLeaf(Uint8List item) => sha256Of([0, ...item]);

Uint8List _node(Uint8List left, Uint8List right) =>
    sha256Of([1, ...left, ...right]);

/// How many hashes the proof of item [index] of [count] has.
int merkleProofLength(int index, int count) {
  var length = 0;
  for (var width = count; width > 1; width = (width + 1) >> 1) {
    if (index ^ 1 < width) length++;
    index >>= 1;
  }
  return length;
}

/// The root that follows from [leaf] and its [proof], or null if the proof
/// doesn't fit this place in the tree.
Uint8List? merkleRoot({
  required Uint8List leaf,
  required int index,
  required int count,
  required List<Uint8List> proof,
}) {
  if (index < 0 || index >= count) return null;
  if (proof.length != merkleProofLength(index, count)) return null;
  var hash = leaf;
  var used = 0;
  for (var width = count; width > 1; width = (width + 1) >> 1) {
    if (index ^ 1 < width) {
      final neighbor = proof[used++];
      hash = index.isOdd ? _node(neighbor, hash) : _node(hash, neighbor);
    }
    index >>= 1;
  }
  return hash;
}
