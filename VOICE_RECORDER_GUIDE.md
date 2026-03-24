# Voice Recorder — คู่มือการนำไปใช้งานในโปรเจ็คอื่น

## สารบัญ

1. [ภาพรวมโปรเจ็ค](#1-ภาพรวมโปรเจ็ค)
2. [Packages ที่ใช้](#2-packages-ที่ใช้)
3. [การตั้งค่า Platform (Android / iOS)](#3-การตั้งค่า-platform-android--ios)
4. [สถาปัตยกรรม Code](#4-สถาปัตยกรรม-code)
5. [อธิบาย Logic ทีละส่วน](#5-อธิบาย-logic-ทีละส่วน)
6. [ขั้นตอนนำไปใช้ในโปรเจ็คอื่น (Step-by-step)](#6-ขั้นตอนนำไปใช้ในโปรเจ็คอื่น-step-by-step)
7. [แก้ไขปรับแต่ง](#7-แก้ไขปรับแต่ง)
8. [ปัญหาที่พบบ่อย & การแก้ไข](#8-ปัญหาที่พบบ่อย--การแก้ไข)

---

## 1. ภาพรวมโปรเจ็ค

แอปบันทึกเสียงที่ทำงานแบบ **"กดค้างเพื่ออัด — ปล่อยนิ้วเพื่อหยุด"** พร้อมฟีเจอร์:

| ฟีเจอร์                    | รายละเอียด                                                |
| -------------------------- | --------------------------------------------------------- |
| Hold-to-Record             | กดค้างปุ่มไมค์เพื่อเริ่มอัด ปล่อยนิ้วเพื่อหยุดทันที       |
| Waveform Visualizer        | แสดงคลื่นเสียง real-time ขณะอัด (27 bars, อัพเดตทุก 60ms) |
| รายการเสียง                | แสดง list ของไฟล์ที่บันทึกไว้ พร้อมเวลาและความยาว         |
| เล่น / หยุดชั่วคราว / หยุด | ฟังเสียงที่บันทึก, pause, stop, เล่นซ้ำได้                |
| ลบ                         | ลบไฟล์เสียงออกจาก list และจากอุปกรณ์                      |

**UX Flow:**

```
กดค้าง → อัดเสียง (แสดง waveform) → ปล่อยนิ้ว → บันทึกไฟล์ → แสดงใน list
                                                                    ↓
                                                        Play / Pause / Stop / Delete
```

---

## 2. Packages ที่ใช้

เพิ่มใน `pubspec.yaml`:

```yaml
dependencies:
  record: ^6.2.0 # บันทึกเสียงจากไมค์
  audioplayers: ^6.6.0 # เล่นไฟล์เสียง
  permission_handler: ^12.0.1 # ขอสิทธิ์ไมค์
  path_provider: ^2.1.5 # หา path สำหรับบันทึกไฟล์
```

### หน้าที่ของแต่ละ package

| Package              | ทำอะไร                                         | Class หลักที่ใช้                                             |
| -------------------- | ---------------------------------------------- | ------------------------------------------------------------ |
| `record`             | เริ่ม/หยุดการอัดเสียง, ดึง amplitude real-time | `AudioRecorder`, `RecordConfig`, `AudioEncoder`, `Amplitude` |
| `audioplayers`       | เล่นไฟล์เสียงที่บันทึกไว้                      | `AudioPlayer`, `DeviceFileSource`, `PlayerState`             |
| `permission_handler` | ขอสิทธิ์ไมค์จากผู้ใช้                          | `Permission.microphone`, `openAppSettings`                   |
| `path_provider`      | หา documents directory ของอุปกรณ์              | `getApplicationDocumentsDirectory()`                         |

---

## 3. การตั้งค่า Platform (Android / iOS)

### 3.1 Android

**ไฟล์:** `android/app/src/main/AndroidManifest.xml`

เพิ่ม permission ก่อน `<application>`:

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.RECORD_AUDIO" />
    <application ...>
```

> **หมายเหตุ:** `minSdkVersion` ต้องเป็น **21+** (ค่า default ของ Flutter ปัจจุบัน ✅)

### 3.2 iOS

**ไฟล์:** `ios/Runner/Info.plist`

เพิ่มภายใน `<dict>`:

```xml
<key>NSMicrophoneUsageDescription</key>
<string>This app needs microphone access to record audio.</string>
```

> **หมายเหตุ:** ข้อความนี้จะแสดงให้ผู้ใช้เห็นตอนขอสิทธิ์ — ควรเปลี่ยนเป็นภาษาไทยถ้าแอปเป็นภาษาไทย

### 3.3 macOS (ถ้าต้องการ)

**ไฟล์:** `macos/Runner/DebugProfile.entitlements` และ `macos/Runner/Release.entitlements`

เพิ่ม:

```xml
<key>com.apple.security.device.audio-input</key>
<true/>
```

---

## 4. สถาปัตยกรรม Code

### โครงสร้างไฟล์

ทั้งหมดอยู่ใน `lib/main.dart` ไฟล์เดียว แบ่งเป็น 3 ส่วน:

```
lib/main.dart
├── MyApp                          (MaterialApp wrapper)
├── RecordingItem                  (Data Model — immutable)
└── VoiceRecorderPage              (StatefulWidget)
    └── _VoiceRecorderPageState
        ├── Audio Resources        (_recorder, _player)
        ├── UI State               (_recordings, _isRecording, _playerState, ...)
        ├── Lifecycle              (initState, dispose)
        ├── Permission Logic       (_ensureMicrophonePermission)
        ├── Recording Logic        (_startRecording, _stopRecording)
        ├── Playback Logic         (_playOrPause, _stopPlayback)
        ├── Deletion Logic         (_deleteRecording)
        ├── Waveform Widget        (_buildWaveform)
        ├── Helpers                (_formatTimestamp, _formatDuration)
        └── Build Methods          (build, _buildRecordingList, _buildRecordButton)
```

### Data Model

```dart
class RecordingItem {
  final String id;           // unique ID (millisecondsSinceEpoch)
  final String filePath;     // path ไฟล์เสียงบนอุปกรณ์
  final DateTime createdAt;  // เวลาที่บันทึก
  final Duration duration;   // ความยาวของคลิป
}
```

### State ที่จัดการ

| ตัวแปร                | ชนิด                  | หน้าที่                                            |
| --------------------- | --------------------- | -------------------------------------------------- |
| `_recordings`         | `List<RecordingItem>` | รายการเสียงทั้งหมด                                 |
| `_isRecording`        | `bool`                | กำลังอัดอยู่หรือไม่                                |
| `_currentlyPlayingId` | `String?`             | ID ของเสียงที่กำลังเล่น (null = ไม่ได้เล่น)        |
| `_playerState`        | `PlayerState`         | สถานะ player (playing, paused, stopped, completed) |
| `_amplitudeLevel`     | `double`              | ระดับเสียง 0.0–1.0 สำหรับ waveform                 |
| `_recordingStartTime` | `DateTime?`           | เวลาเริ่มอัด (ใช้คำนวณ duration)                   |

---

## 5. อธิบาย Logic ทีละส่วน

### 5.1 Hold-to-Record (กดค้างเพื่ออัด)

```dart
GestureDetector(
  onTapDown: (_) => _startRecording(),   // นิ้วแตะจอ → เริ่มอัดทันที
  onTapUp: (_) => _stopRecording(),      // ยกนิ้วขึ้น → หยุดอัด
  onTapCancel: () => _stopRecording(),   // นิ้วเลื่อนออก → หยุดอัด
  child: /* ปุ่มไมค์ */,
)
```

> **ทำไมไม่ใช้ `onLongPress`?** เพราะ `onLongPress` มี delay ~500ms ก่อนจะ trigger ทำให้รู้สึกไม่ตอบสนอง ส่วน `onTapDown` trigger ทันทีที่นิ้วสัมผัสจอ

### 5.2 เริ่มอัดเสียง (`_startRecording`)

```dart
Future<void> _startRecording() async {
  if (_isRecording) return;                              // 1. ป้องกันอัดซ้ำ

  final granted = await _ensureMicrophonePermission();   // 2. ขอสิทธิ์ไมค์
  if (!granted) return;

  final dir = await getApplicationDocumentsDirectory();  // 3. หา path
  final filePath = '${dir.path}/rec_${DateTime.now().millisecondsSinceEpoch}.m4a';
                                                         //    ↑ ชื่อไม่ซ้ำ

  await _recorder.start(                                 // 4. เริ่มอัด
    const RecordConfig(encoder: AudioEncoder.aacLc),     //    format: AAC-LC (.m4a)
    path: filePath,
  );

  _recordingStartTime = DateTime.now();                  // 5. จับเวลา

  _amplitudeSub = _recorder                              // 6. ดึง amplitude
    .onAmplitudeChanged(const Duration(milliseconds: 60))
    .listen((amp) {
      final normalized = ((amp.current + 60) / 60).clamp(0.0, 1.0);
      setState(() => _amplitudeLevel = normalized);
    });

  setState(() => _isRecording = true);                   // 7. อัพเดต UI
}
```

**Amplitude (คลื่นเสียง):**

- `amp.current` = ค่า dBFS (0 = ดังสุด, -60 = เงียบ)
- แปลงเป็น 0.0–1.0: `(amp.current + 60) / 60`

### 5.3 หยุดอัดเสียง (`_stopRecording`)

```dart
Future<void> _stopRecording() async {
  if (!_isRecording) return;

  _amplitudeSub?.cancel();                 // 1. หยุดฟัง amplitude
  _amplitudeSub = null;

  final path = await _recorder.stop();     // 2. หยุดอัด → ได้ path ไฟล์

  setState(() {                            // 3. reset UI state
    _isRecording = false;
    _amplitudeLevel = 0.0;
  });

  if (path == null) return;

  final duration = DateTime.now()          // 4. คำนวณความยาว
    .difference(_recordingStartTime!);

  final item = RecordingItem(...);         // 5. สร้าง item
  setState(() => _recordings.add(item));   // 6. เพิ่มใน list
}
```

### 5.4 เล่นเสียง (`_playOrPause`)

```dart
Future<void> _playOrPause(RecordingItem item) async {
  // กรณี 1: กด track ที่กำลังเล่นอยู่ → toggle pause/resume
  if (_currentlyPlayingId == item.id) {
    if (_playerState == PlayerState.playing) {
      await _player.pause();
    } else {
      await _player.resume();
    }
    return;
  }

  // กรณี 2: กด track ใหม่ → stop track เก่า แล้วเล่น track ใหม่
  await _player.stop();
  setState(() => _currentlyPlayingId = item.id);
  await _player.play(DeviceFileSource(item.filePath));
}
```

**Auto-reset เมื่อเล่นจบ:**

```dart
_player.onPlayerStateChanged.listen((state) {
  if (state == PlayerState.completed || state == PlayerState.stopped) {
    _currentlyPlayingId = null;  // reset → ปุ่ม Play กลับมาให้กดเล่นซ้ำ
  }
});
```

### 5.5 ลบเสียง (`_deleteRecording`)

```dart
Future<void> _deleteRecording(RecordingItem item) async {
  if (_currentlyPlayingId == item.id) await _stopPlayback();  // หยุดเล่นก่อน

  final file = File(item.filePath);
  if (await file.exists()) await file.delete();               // ลบไฟล์จากอุปกรณ์

  setState(() => _recordings.removeWhere((r) => r.id == item.id));  // ลบจาก list
}
```

### 5.6 Waveform Visualizer

27 bars แสดงคลื่นเสียง แต่ละ bar สูงเท่าไหร่ขึ้นอยู่กับ:

- `_amplitudeLevel` (0.0–1.0) — ระดับเสียงปัจจุบัน
- `shapeFactor` — bar ตรงกลางสูงกว่าริม (เพื่อให้เป็นทรง waveform)

```
ความสูง = 4 + (48 - 4) × amplitudeLevel × shapeFactor
```

### 5.7 Resource Disposal

```dart
@override
void dispose() {
  _recorder.dispose();   // ปิด recorder → ปล่อย native resource
  _player.dispose();     // ปิด player → ปล่อย native resource
  super.dispose();
}
```

> **สำคัญมาก:** ถ้าลืม dispose จะเกิด memory leak บน native platform

---

## 6. ขั้นตอนนำไปใช้ในโปรเจ็คอื่น (Step-by-step)

### Step 1: เพิ่ม Dependencies

```bash
flutter pub add record audioplayers permission_handler path_provider
```

### Step 2: ตั้งค่า Android

เปิด `android/app/src/main/AndroidManifest.xml` เพิ่ม:

```xml
<uses-permission android:name="android.permission.RECORD_AUDIO" />
```

### Step 3: ตั้งค่า iOS

เปิด `ios/Runner/Info.plist` เพิ่มภายใน `<dict>`:

```xml
<key>NSMicrophoneUsageDescription</key>
<string>แอปนี้ต้องการใช้ไมค์เพื่อบันทึกเสียง</string>
```

### Step 4: คัดลอก Code

คัดลอกจาก `lib/main.dart`:

- **Data Model:** class `RecordingItem` (บรรทัด 38–46)
- **Page ทั้งหมด:** class `VoiceRecorderPage` + `_VoiceRecorderPageState` (บรรทัด 52–378)

### Step 5: เรียกใช้

```dart
// จาก page ใดก็ได้:
Navigator.push(
  context,
  MaterialPageRoute(builder: (_) => const VoiceRecorderPage()),
);

// หรือใส่ใน tab / bottom navigation:
const VoiceRecorderPage()
```

### Step 6: Run

```bash
flutter pub get
flutter run
```

---

## 7. แก้ไขปรับแต่ง

### เปลี่ยน Format เสียง

ในฟังก์ชัน `_startRecording()` เปลี่ยน encoder:

| Format           | Code                 | นามสกุล | Platform      |
| ---------------- | -------------------- | ------- | ------------- |
| AAC-LC (default) | `AudioEncoder.aacLc` | `.m4a`  | ทุก platform  |
| WAV (ไม่บีบอัด)  | `AudioEncoder.wav`   | `.wav`  | ทุก platform  |
| FLAC (lossless)  | `AudioEncoder.flac`  | `.flac` | ไม่รองรับ Web |
| Opus             | `AudioEncoder.opus`  | `.opus` | ไม่รองรับ iOS |

```dart
// เปลี่ยนเป็น WAV:
final filePath = '${dir.path}/rec_${DateTime.now().millisecondsSinceEpoch}.wav';
await _recorder.start(
  const RecordConfig(encoder: AudioEncoder.wav),
  path: filePath,
);
```

### เปลี่ยน Sample Rate / Bit Rate

```dart
RecordConfig(
  encoder: AudioEncoder.aacLc,
  sampleRate: 44100,   // default: 44100 Hz
  bitRate: 128000,     // default: 128 kbps
  numChannels: 1,      // 1 = mono, 2 = stereo
)
```

### เปลี่ยน Waveform ให้ bars น้อยลง/มากขึ้น

ในฟังก์ชัน `_buildWaveform()`:

```dart
const barCount = 27;  // เปลี่ยนตัวเลขนี้ (เช่น 15, 40)
```

### ปรับความไวของ Amplitude

```dart
// อัพเดตถี่ขึ้น (ค่ายิ่งน้อย = ไวขึ้น):
_recorder.onAmplitudeChanged(const Duration(milliseconds: 60))

// เปลี่ยนช่วง normalize (ค่า -60 คือ floor):
final normalized = ((amp.current + 60) / 60).clamp(0.0, 1.0);
//                                    ^^ ลดเลขนี้ = ไวขึ้น (เช่น 40)
```

### เปลี่ยนที่เก็บไฟล์

```dart
// Documents (ถาวร — ไม่ถูกลบอัตโนมัติ):
final dir = await getApplicationDocumentsDirectory();

// Temp (อาจถูกลบโดย OS):
final dir = await getTemporaryDirectory();

// External Storage (Android only):
final dir = await getExternalStorageDirectory();
```

---

## 8. ปัญหาที่พบบ่อย & การแก้ไข

| ปัญหา                        | สาเหตุ                                           | วิธีแก้                                                       |
| ---------------------------- | ------------------------------------------------ | ------------------------------------------------------------- |
| `MissingPluginException`     | ยังไม่ได้ run `flutter pub get` หรือต้อง rebuild | `flutter clean && flutter pub get && flutter run`             |
| ไมค์ไม่ทำงานบน iOS Simulator | iOS Simulator ไม่รองรับไมค์                      | ทดสอบบน **อุปกรณ์จริง** เท่านั้น                              |
| Permission denied ถาวร       | ผู้ใช้กด "Don't Allow"                           | แอปแสดง SnackBar พร้อมปุ่ม "Settings" ให้เปิดเอง              |
| เสียงไม่เล่น                 | path ไฟล์ผิด หรือไฟล์ถูกลบ                       | ตรวจสอบ `File(path).existsSync()` ก่อนเล่น                    |
| Build error บน Android       | ลืมเพิ่ม `RECORD_AUDIO` permission               | เพิ่มใน `AndroidManifest.xml`                                 |
| Memory leak                  | ลืม `dispose()` recorder/player                  | ต้อง dispose ทั้ง `_recorder` และ `_player` ใน `dispose()`    |
| `onTapDown` ไม่ทำงาน         | ใช้ `onLongPress` แทน                            | ต้องใช้ `onTapDown` / `onTapUp` / `onTapCancel` เท่านั้น      |
| เสียงเล่นซ้อนกัน             | ไม่ได้ stop track เก่าก่อนเล่นใหม่               | `_playOrPause()` มี `await _player.stop()` ก่อน play ใหม่แล้ว |

---

## Quick Copy — โค้ดขั้นต่ำที่ต้องใช้

ถ้าต้องการคัดลอกเฉพาะ **แค่ฟีเจอร์อัดเสียง** (ไม่รวม UI) ใช้โค้ดนี้:

```dart
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

class SimpleRecorder {
  final AudioRecorder _recorder = AudioRecorder();

  Future<bool> requestPermission() async {
    final status = await Permission.microphone.request();
    return status.isGranted;
  }

  Future<void> startRecording(String fileName) async {
    final dir = await getApplicationDocumentsDirectory();
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: '${dir.path}/$fileName.m4a',
    );
  }

  Future<String?> stopRecording() async {
    return await _recorder.stop();
  }

  void dispose() {
    _recorder.dispose();
  }
}
```

> **Dart SDK:** โปรเจ็คนี้ใช้ `sdk: ^3.9.2` — ถ้าโปรเจ็คปลายทางใช้ SDK เก่ากว่า ต้องตรวจสอบ compatibility ของ packages
