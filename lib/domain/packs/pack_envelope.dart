import '../../core/errors/app_failure.dart';
import '../../data_sources/region_code.dart';

/// The content of one published pack file: what it is and the data.
///
/// It has no timestamp, so the same inputs give the same bytes and an
/// unchanged pack keeps its SHA-256 across builds. Files are compact JSON in
/// UTF-8.
final class PackEnvelope {
  const PackEnvelope({
    required this.pack,
    required this.shard,
    required this.formatVersion,
    required this.buildRevision,
    required this.region,
    required this.versionControl,
    this.sourceVersions = const {},
    required this.data,
  });

  /// `PackSpec.id`.
  final String pack;

  /// '' for an unsharded pack.
  final String shard;
  final int formatVersion;
  final int buildRevision;
  final RegionCode region;

  /// Upstream `VersionControl` of [region] that [data] was built from.
  final String versionControl;

  /// `VersionControl` per source region code that [data] was built from.
  final Map<String, String> sourceVersions;

  /// `PackSpec.encode` output.
  final Map<String, Object?> data;

  /// Throws [ParseFailure] when a field is missing or has the wrong type.
  factory PackEnvelope.fromJson(Map<String, Object?> json) {
    T read<T>(String key) {
      final value = json[key];
      if (value is! T) {
        throw ParseFailure(
          'Pack envelope requires `$key` (${T.toString()})',
          source: key,
        );
      }
      return value;
    }

    final RegionCode region;
    try {
      region = RegionCode.parse(read<String>('region'));
    } on FormatException catch (error) {
      throw ParseFailure(error.message, source: 'region');
    }
    final sourceVersions = <String, String>{};
    final rawSources = json['sourceVersions'];
    if (rawSources is Map) {
      for (final MapEntry(:key, :value) in rawSources.entries) {
        if (key is! String || value is! String) {
          throw const ParseFailure(
            'Pack envelope sourceVersions must map region codes to versions',
            source: 'sourceVersions',
          );
        }
        sourceVersions[key] = value;
      }
    } else if (rawSources != null) {
      throw const ParseFailure(
        'Pack envelope sourceVersions must be an object',
        source: 'sourceVersions',
      );
    }
    return PackEnvelope(
      pack: read<String>('pack'),
      shard: read<String>('shard'),
      formatVersion: read<int>('formatVersion'),
      buildRevision: read<int>('buildRevision'),
      region: region,
      versionControl: read<String>('versionControl'),
      sourceVersions: sourceVersions,
      data: Map<String, Object?>.from(read<Map<Object?, Object?>>('data')),
    );
  }

  /// The key order is part of the file format: the builder's output must be
  /// byte-identical for identical inputs.
  Map<String, Object?> toJson() {
    return {
      'pack': pack,
      'shard': shard,
      'formatVersion': formatVersion,
      'buildRevision': buildRevision,
      'region': region.value,
      'versionControl': versionControl,
      'sourceVersions': sourceVersions,
      'data': data,
    };
  }
}
