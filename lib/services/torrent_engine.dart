/// Retired in v1.15.
///
/// The pure-Dart engine (dtorrent_task_v2) could find peers but remote peers
/// dropped its connections right after the handshake on Jeeban's phone —
/// with and without a VPN, on healthy swarms, in debug and release builds.
/// v1.13's external-client streaming had already proven the phone + network
/// torrent fine, so v1.15 uses the hybrid model (see download_queue.dart):
/// LibreTorrent transfers, this app measures real on-disk progress.
///
/// This file stays as a stub so the project history is honest and the seam
/// remains: if a maintained in-app engine appears, re-implement transfers
/// behind DownloadQueue without touching the UI.
library;
