import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

void main() {
  runApp(const MyApp());
}

// ─────────────────────────────────────────────────────────────────────────────
// App
// ─────────────────────────────────────────────────────────────────────────────

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Voice Recorder',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple), useMaterial3: true),
      home: const VoiceRecorderPage(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Data Model
// ─────────────────────────────────────────────────────────────────────────────

class RecordingItem {
  final String id;
  final String filePath;
  final DateTime createdAt;
  final Duration duration;

  const RecordingItem({required this.id, required this.filePath, required this.createdAt, required this.duration});
}

// ─────────────────────────────────────────────────────────────────────────────
// Page
// ─────────────────────────────────────────────────────────────────────────────

class VoiceRecorderPage extends StatefulWidget {
  const VoiceRecorderPage({super.key});

  @override
  State<VoiceRecorderPage> createState() => _VoiceRecorderPageState();
}

class _VoiceRecorderPageState extends State<VoiceRecorderPage> {
  // ── Audio resources ──────────────────────────────────────────────────────────
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();

  // ── UI state ─────────────────────────────────────────────────────────────────
  final List<RecordingItem> _recordings = [];
  bool _isRecording = false;
  String? _currentlyPlayingId;
  PlayerState _playerState = PlayerState.stopped;
  StreamSubscription<Amplitude>? _amplitudeSub;
  double _amplitudeLevel = 0.0;
  DateTime? _recordingStartTime;

  // ── Lifecycle ────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _player.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() {
        _playerState = state;
        // Clear the active track indicator once playback finishes naturally.
        if (state == PlayerState.completed || state == PlayerState.stopped) {
          _currentlyPlayingId = null;
        }
      });
    });
  }

  @override
  void dispose() {
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  // ── Permission ───────────────────────────────────────────────────────────────

  Future<bool> _ensureMicrophonePermission() async {
    final status = await Permission.microphone.request();

    if (status.isPermanentlyDenied && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Microphone permission is permanently denied. Enable it in Settings.'),
          action: SnackBarAction(label: 'Settings', onPressed: openAppSettings),
        ),
      );
    }

    return status.isGranted;
  }

  // ── Recording ────────────────────────────────────────────────────────────────

  Future<void> _startRecording() async {
    if (_isRecording) return;

    final granted = await _ensureMicrophonePermission();
    if (!granted) return;

    final dir = await getApplicationDocumentsDirectory();
    final filePath = '${dir.path}/rec_${DateTime.now().millisecondsSinceEpoch}.m4a';

    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: filePath);
    _recordingStartTime = DateTime.now();

    _amplitudeSub = _recorder.onAmplitudeChanged(const Duration(milliseconds: 60)).listen((amp) {
      if (!mounted) return;
      // amp.current เป็น dBFS (0 = max, -60 = silence)
      final normalized = ((amp.current + 60) / 60).clamp(0.0, 1.0);
      setState(() => _amplitudeLevel = normalized);
    });

    if (mounted) setState(() => _isRecording = true);
  }

  Future<void> _stopRecording() async {
    if (!_isRecording) return;

    _amplitudeSub?.cancel();
    _amplitudeSub = null;

    final path = await _recorder.stop();
    if (!mounted) return;

    setState(() {
      _isRecording = false;
      _amplitudeLevel = 0.0;
    });

    if (path == null) return;

    final duration = _recordingStartTime != null ? DateTime.now().difference(_recordingStartTime!) : Duration.zero;
    _recordingStartTime = null;
    final item = RecordingItem(id: DateTime.now().millisecondsSinceEpoch.toString(), filePath: path, createdAt: DateTime.now(), duration: duration);
    setState(() => _recordings.add(item));
  }

  // ── Playback ─────────────────────────────────────────────────────────────────

  /// Plays a recording, or pauses/resumes if it is already the active track.
  Future<void> _playOrPause(RecordingItem item) async {
    if (_currentlyPlayingId == item.id) {
      if (_playerState == PlayerState.playing) {
        await _player.pause();
      } else {
        // Resume from paused state (also handles "replay" after completion
        // because _currentlyPlayingId is cleared on completion, so this
        // branch is only reached when paused).
        await _player.resume();
      }
      return;
    }

    // A different track was selected – stop whatever is playing and start fresh.
    await _player.stop();
    setState(() => _currentlyPlayingId = item.id);
    await _player.play(DeviceFileSource(item.filePath));
  }

  Future<void> _stopPlayback() async {
    await _player.stop();
  }

  // ── Deletion ─────────────────────────────────────────────────────────────────

  Future<void> _deleteRecording(RecordingItem item) async {
    if (_currentlyPlayingId == item.id) await _stopPlayback();

    final file = File(item.filePath);
    if (await file.exists()) await file.delete();

    if (mounted) {
      setState(() => _recordings.removeWhere((r) => r.id == item.id));
    }
  }

  // ── Waveform ──────────────────────────────────────────────────────────────────

  Widget _buildWaveform() {
    const barCount = 27;
    return SizedBox(
      height: 52,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: List.generate(barCount, (i) {
          final distFromCenter = (i - barCount ~/ 2).abs() / (barCount ~/ 2);
          final shapeFactor = 1.0 - distFromCenter * 0.55;
          final minH = 4.0;
          final maxH = 48.0;
          final targetH = minH + (maxH - minH) * _amplitudeLevel * shapeFactor;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 60),
            curve: Curves.easeOut,
            width: 3.5,
            height: targetH,
            margin: const EdgeInsets.symmetric(horizontal: 1.5),
            decoration: BoxDecoration(
              color: Color.lerp(Colors.red.shade200, Colors.red.shade600, _amplitudeLevel * shapeFactor),
              borderRadius: BorderRadius.circular(4),
            ),
          );
        }),
      ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────

  String _formatTimestamp(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '${dt.day}/${dt.month}/${dt.year}  $h:$m:$s';
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(title: const Text('Voice Recorder'), centerTitle: true, backgroundColor: theme.colorScheme.inversePrimary),
      body: Column(
        children: [
          Expanded(child: _buildRecordingList(theme)),
          _buildRecordButton(theme),
        ],
      ),
    );
  }

  Widget _buildRecordingList(ThemeData theme) {
    if (_recordings.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.mic_none, size: 64, color: Colors.grey),
            SizedBox(height: 12),
            Text(
              'No recordings yet.\nHold the button below to start.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 15),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      itemCount: _recordings.length,
      itemBuilder: (context, index) {
        final item = _recordings[index];
        final isActive = _currentlyPlayingId == item.id;
        final isPlaying = isActive && _playerState == PlayerState.playing;
        final isPaused = isActive && _playerState == PlayerState.paused;

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          elevation: isActive ? 4 : 1,
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: isActive ? theme.colorScheme.primary : theme.colorScheme.primaryContainer,
              child: Text(
                '${index + 1}',
                style: TextStyle(color: isActive ? theme.colorScheme.onPrimary : theme.colorScheme.onPrimaryContainer, fontWeight: FontWeight.bold),
              ),
            ),
            title: Text('Recording ${index + 1}', style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${_formatTimestamp(item.createdAt)}  ·  ${_formatDuration(item.duration)}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── Play / Pause ──────────────────────────────────────
                IconButton(
                  tooltip: isPlaying ? 'Pause' : 'Play',
                  icon: Icon(isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled, color: theme.colorScheme.primary, size: 32),
                  onPressed: () => _playOrPause(item),
                ),
                // ── Stop (only while active) ──────────────────────────
                if (isPlaying || isPaused)
                  IconButton(
                    tooltip: 'Stop',
                    icon: Icon(Icons.stop_circle, color: Colors.orange.shade700, size: 32),
                    onPressed: _stopPlayback,
                  ),
                // ── Delete ────────────────────────────────────────────
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_outline, color: Colors.red, size: 28),
                  onPressed: () => _deleteRecording(item),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRecordButton(ThemeData theme) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Status label with animated crossfade
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                _isRecording ? '● Recording...' : 'Hold to Record',
                key: ValueKey(_isRecording),
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: _isRecording ? Colors.red : Colors.grey),
              ),
            ),
            const SizedBox(height: 12),
            // Waveform visualizer (shown only while recording)
            AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: _isRecording ? _buildWaveform() : const SizedBox(height: 52)),
            const SizedBox(height: 12),
            // Hold-to-record button — zero-latency via onTapDown
            GestureDetector(
              onTapDown: (_) => _startRecording(),
              onTapUp: (_) => _stopRecording(),
              onTapCancel: () => _stopRecording(),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: _isRecording ? 90 : 76,
                height: _isRecording ? 90 : 76,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _isRecording ? Colors.red : theme.colorScheme.primary,
                  boxShadow: [
                    BoxShadow(
                      color: (_isRecording ? Colors.red : theme.colorScheme.primary).withValues(alpha: 0.45),
                      blurRadius: _isRecording ? 24 : 12,
                      spreadRadius: _isRecording ? 6 : 2,
                    ),
                  ],
                ),
                child: Icon(_isRecording ? Icons.mic : Icons.mic_none, color: Colors.white, size: 38),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
