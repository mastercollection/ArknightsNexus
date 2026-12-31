import 'dart:io';

import 'package:arknight_nexus/core/platform/app_platform.dart';
import 'package:arknight_nexus/services/diagnostics_service.dart';
import 'package:path/path.dart' as p;

/// The folder of the fake log file, as the platform running the test writes
/// paths: the app splits them with the platform's own rules.
final fakeLogFolder = Platform.isWindows ? r'C:\logs' : '/logs';
final fakeLogFilePath = p.join(fakeLogFolder, 'app.log');

/// Deterministic [DiagnosticsService] for widget tests.
class FakeDiagnosticsService implements DiagnosticsService {
  FakeDiagnosticsService({
    DiagnosticsSummary? summary,
    this.recentLog = 'sample log line',
  }) : summary = summary ??
            DiagnosticsSummary(
              appVersion: '1.2.3+4',
              platform: AppPlatform.windows,
              logFilePath: fakeLogFilePath,
            );

  final DiagnosticsSummary summary;
  final String recentLog;

  int exportCalls = 0;
  int openFolderCalls = 0;

  @override
  Future<DiagnosticsSummary> getSummary() async => summary;

  @override
  Future<String> readRecentLog({int maxLines = 200}) async => recentLog;

  @override
  Future<String> exportLog() async {
    exportCalls += 1;
    return '${Directory.systemTemp.path}/diagnostics-export.log';
  }

  @override
  Future<void> openLogFolder() async {
    openFolderCalls += 1;
  }
}
