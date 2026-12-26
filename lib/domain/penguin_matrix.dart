/// Penguin Stats drop matrix domain model, ported from the Tauri
/// implementation in `src/services/operators.ts`.
library;

import 'dart:convert';

/// Penguin Stats server regions.
enum PenguinServer {
  cn('CN'),
  us('US'),
  jp('JP'),
  kr('KR');

  const PenguinServer(this.value);

  final String value;
}

/// A single stage drop entry for an item from Penguin Stats.
class PenguinMatrixEntry {
  const PenguinMatrixEntry({
    required this.stageId,
    required this.itemId,
    required this.quantity,
    required this.times,
    required this.dropRate,
    this.start,
    this.end,
  });

  /// Penguin Stats' id: the game's stage id, with `_perm` appended for the
  /// permanent copy of an event stage; a few are no stages at all
  /// (`recruit`, `randomMaterial_1`).
  final String stageId;
  final String itemId;

  /// Items dropped over [times] clears.
  final int quantity;
  final int times;

  /// [quantity] per clear; above 1 where a clear gives several.
  final double dropRate;

  /// The period the row counts, in epoch milliseconds. A row without an
  /// [end] is still collecting.
  final int? start;
  final int? end;
}

/// The whole drop matrix of one server: every stage and item, with the rows
/// of periods that have ended.
class PenguinMatrix {
  const PenguinMatrix({
    required this.server,
    required this.fetchedAt,
    this.rows = const [],
  });

  /// Version of [toJson]; a stored copy with another one is not read.
  static const storageVersion = 1;

  final PenguinServer server;

  /// When the matrix was downloaded.
  final DateTime fetchedAt;

  /// Rows with at least one clear and one drop, in the API's order. A stage
  /// and item pair has one row per drop period (see [PenguinMatrixEntry.start]
  /// and [PenguinMatrixEntry.end]).
  final List<PenguinMatrixEntry> rows;

  /// Reads the body of `result/matrix`: `{"matrix": [...]}`, or the bare
  /// list. Rows without a stage, an item, a clear or a drop are left out.
  /// Throws [FormatException] when [body] is neither shape.
  factory PenguinMatrix.fromApiBody(
    String body, {
    required PenguinServer server,
    required DateTime fetchedAt,
  }) {
    final Object? payload = jsonDecode(body);
    final Object? matrix = payload is Map ? payload['matrix'] : payload;
    if (matrix is! List) {
      throw const FormatException('Penguin Stats matrix: no row list');
    }
    return PenguinMatrix(
      server: server,
      fetchedAt: fetchedAt,
      rows: [
        for (final raw in matrix)
          if (raw is Map)
            if (_apiRow(raw) case final row?) row,
      ],
    );
  }

  /// Reads [toJson]; null for anything else (another version, a damaged
  /// copy, another server's matrix).
  static PenguinMatrix? tryFromJson(Object? json, PenguinServer server) {
    if (json is! Map ||
        json['v'] != storageVersion ||
        json['server'] != server.value) {
      return null;
    }
    final fetchedAt = switch (json['fetchedAt']) {
      final String text => DateTime.tryParse(text),
      _ => null,
    };
    final rows = json['rows'];
    if (fetchedAt == null || rows is! List) {
      return null;
    }
    final entries = <PenguinMatrixEntry>[];
    for (final row in rows) {
      if (row
          case [
            final String stageId,
            final String itemId,
            final int times,
            final int quantity,
            final int? start,
            final int? end,
          ] when times > 0 && quantity > 0) {
        entries.add(
          PenguinMatrixEntry(
            stageId: stageId,
            itemId: itemId,
            quantity: quantity,
            times: times,
            dropRate: quantity / times,
            start: start,
            end: end,
          ),
        );
      } else {
        return null;
      }
    }
    return PenguinMatrix(server: server, fetchedAt: fetchedAt, rows: entries);
  }

  /// The stored form: a row is `[stageId, itemId, times, quantity, start,
  /// end]`, about a third of the API's size.
  Map<String, Object?> toJson() {
    return {
      'v': storageVersion,
      'server': server.value,
      'fetchedAt': fetchedAt.toUtc().toIso8601String(),
      'rows': [
        for (final row in rows)
          [
            row.stageId,
            row.itemId,
            row.times,
            row.quantity,
            row.start,
            row.end,
          ],
      ],
    };
  }
}

PenguinMatrixEntry? _apiRow(Map<Object?, Object?> raw) {
  final stageId = raw['stageId'];
  final itemId = raw['itemId'];
  final times =
      switch (raw['times']) { final num value => value.toInt(), _ => 0 };
  final quantity =
      switch (raw['quantity']) { final num value => value.toInt(), _ => 0 };
  if (stageId is! String ||
      stageId.isEmpty ||
      itemId is! String ||
      itemId.isEmpty ||
      times <= 0 ||
      quantity <= 0) {
    return null;
  }
  return PenguinMatrixEntry(
    stageId: stageId,
    itemId: itemId,
    quantity: quantity,
    times: times,
    dropRate: quantity / times,
    start: switch (raw['start']) {
      final num value => value.toInt(),
      _ => null
    },
    end: switch (raw['end']) { final num value => value.toInt(), _ => null },
  );
}
