# JARVIS iOS App

A native iOS app for the JARVIS personal AI assistant, built with SwiftUI and Swift Package Manager.

## Features

### Core Features
- **Voice Assistant**: Full voice interaction with wake word detection, STT, and TTS
- **Chat Interface**: Streaming chat with true token-by-token streaming
- **Local LLM**: On-device LLM inference via llama.cpp/MLX with Metal acceleration
- **Server Sync**: WebSocket + REST API with offline queue
- **Voice Pipeline**: Piper TTS, faster-whisper STT, OpenWakeWord wake word
- **Camera + Vision**: CameraX, Vision OCR, face detection, barcode scanning

### iOS 17+ Features
- **Live Activities**: Voice session on Lock Screen & Dynamic Island
- **Lock Screen Widgets**: Quick voice activation
- **Home Screen Widgets**: Status + quick actions
- **App Intents / Siri Shortcuts**: "Hey Siri, ask JARVIS..."
- **Live Activities**: Persistent voice session indicator
- **App Intents**: Deep Siri integration

### Hardware Access
- Camera + Vision (OCR, faces, barcodes)
- Microphone + Speech Recognition
- Location + Geofencing
- Sensors (accelerometer, gyroscope, proximity)
- Bluetooth, Network, Files
- Notifications, Siri Shortcuts

### Architecture
- **MVVM + SwiftUI** with `@Observable` / `@ObservableObject`
- **Swift Package Manager** for dependencies
- **Swift Concurrency** (async/await, actors)
- **Combine** for reactive streams
- **Core Data** for offline persistence
- **Keychain** for secure token storage

## Project Structure

```
JARVISiOS/
├── Package.swift                          # Swift Package Manager manifest
├── JARVISiOS.xcodeproj/                   # Xcode project (to be generated)
├── JARVISApp/                             # Main app target
│   ├── JARVISApp.swift                    # App entry point
│   ├── Models/                            # Data models
│   │   ├── Message.swift
│   │   ├── Settings.swift
│   │   ├── KeychainHelper.swift
│   │   └── AppSettingsManager.swift
│   ├── Services/                          # Core services
│   │   ├── Voice/                         # VoiceManager (STT/TTS/Wake)
│   │   ├── LLM/                           # LocalLLM (llama.cpp/MLX)
│   │   ├── Sync/                          # ServerSync (WS + REST)
│   │   ├── Location/                      # LocationManager
│   │   └── Camera/                        # CameraManager + Vision
│   ├── UI/                                # SwiftUI Views
│   │   ├── Views/                         # Main views
│   │   ├── Widgets/                       # Widget extensions
│   │   └── Extensions/                    # View extensions
│   ├── Extensions/                        # Shared extensions
│   ├── Resources/                         # Info.plist, entitlements
│   └── JARVISApp.swift                    # App entry point
├── JARVISIntents/                         # App Intents target
│   └── AskJarvisIntent.swift
├── JARVISWidgets/                         # Widget Extension target
│   └── JARVISLockScreenWidget.swift
├── JARVISLiveActivity/                    # Live Activity target
│   └── JARVISLiveActivity.swift
└── JARVISiOS.xcodeproj/                   # Xcode project (generate with `swift package generate-xcodeproj`)
```

## Requirements

- **iOS 17.0+** (iOS 17.2+ recommended for full App Intents support)
- **Xcode 15.2+** (Xcode 15.3+ recommended)
- **Swift 5.9+**
- **Apple Developer Account** (for device testing, push notifications, App Store)

## Dependencies

```swift
dependencies: [
    .package(url: "https://github.com/ml-explore/mlx-swift.git", from: "0.12.0"),
    .package(url: "https://github.com/gerasimos/whisper.cpp-swift", from: "1.0.0"),
    .package(url: "https://github.com/supabase/supabase-swift", from: "2.0.0"),
]
```

Note: `llama.cpp` Swift bindings and `openwakeword` need to be added as local packages or via CocoaPods/Carthage.

## Building

### Generate Xcode Project
```bash
cd JARVISiOS
swift package generate-xcodeproj
open JARVISiOS.xcodeproj
```

### Build for Device
1. Select your development team in Signing & Capabilities
2. Enable required capabilities:
   - App Groups (`group.com.jarvis.ios`)
   - Push Notifications
   - Background Modes (Audio, Location, Background Fetch)
   - SiriKit
   - Widgets
   - Live Activities
   - App Intents
3. Build and run on device (simulator has limited microphone/camera access)

## Configuration

### Server Configuration
Edit `JARVISApp/Models/AppSettingsManager.swift`:
```swift
apiBaseURL = "https://your-jarvis-server.com"  // Your JARVIS server URL
```

### API Token
On first launch, enter your `JARVIS_API_TOKEN` in the gate view, or pre-configure in `AppSettingsManager`.

### Permissions
The app requests these permissions on first launch:
- Microphone (voice input)
- Camera (vision/photo)
- Location (when in use + background)
- Speech Recognition
- Notifications
- Face ID / Touch ID

## Project Structure Details

### Core Services

#### VoiceManager (`Services/Voice/VoiceManager.swift`)
- Speech recognition via `SFSpeechRecognizer` + `faster-whisper` fallback
- Piper TTS synthesis (offline neural TTS)
- Wake word detection via OpenWakeWord / Vosk
- Real-time audio visualization

#### LocalLLM (`Services/LLM/LocalLLM.swift`)
- llama.cpp Swift bindings with Metal GPU acceleration
- Model management (download, load, unload, delete)
- Streaming token generation with callbacks
- Metal GPU acceleration (35 layers on Apple Silicon)

#### ServerSync (`Services/Sync/ServerSync.swift`)
- WebSocket for real-time chat streaming
- REST API for commands and health checks
- Offline message queue with auto-sync
- Automatic reconnection with exponential backoff
- Ping/pong keepalive (15s interval)

#### VoiceManager
- Speech recognition (Apple Speech + faster-whisper fallback)
- Piper TTS (offline neural TTS)
- Wake word detection (OpenWakeWord / Vosk)
- Real-time audio visualization

#### LocationManager
- Background location with geofencing
- Significant location changes
- Reverse geocoding
- Background location updates

#### CameraManager
- CameraX-style session management
- Photo capture + video recording
- Vision: Face detection, OCR, barcode scanning
- Real-time frame processing

### UI Components

#### ContentView
- Tab-based navigation (Chat, Voice, Camera, Settings)
- Real-time streaming chat bubbles
- True token-by-token streaming
- Voice activation button with haptic feedback

#### VoiceView
- Full-screen voice interface
- Real-time waveform visualization
- Live transcription display
- Wake word activation

#### SettingsView
- Account management
- Voice settings (TTS, STT, wake word)
- LLM configuration
- Camera settings
- Privacy controls
- Appearance customization

#### Widgets
- Lock Screen Widget (circular, rectangular, inline)
- Home Screen Widget (small, medium, large)
- Quick actions (Voice, Camera, Chat, Settings)

### Live Activity
- Dynamic Island integration
- Lock Screen persistent voice session
- Real-time transcription display
- Token generation speed indicator
- Avatar state animation (listening, thinking, speaking)

### App Intents / Siri Shortcuts
- `AskJarvisIntent` - Natural language queries
- `ControlJarvisIntent` - Voice commands for settings
- `AskJarvisAboutIntent` - Topic queries
- `JarvisQueryIntent` - Direct queries

## Building for Production

### Code Signing
1. Create App ID: `com.jarvis.ios`
2. Enable capabilities in Apple Developer Portal
3. Create provisioning profiles
3. Configure code signing in Xcode

### App Store Connect
1. Create app record in App Store Connect
2. Configure App Store metadata
3. Submit for review

### TestFlight
1. Upload build to TestFlight
2. Add internal/external testers
3. Collect feedback

## Troubleshooting

### Common Issues

**Microphone not working on simulator**
- Test on physical device (simulator has limited audio support)

**Live Activity not showing**
- Ensure `NSSupportsLiveActivities` in Info.plist
- Check ActivityKit entitlement

**Siri Shortcuts not appearing**
- Verify App Intents target is included
- Check `NSUserActivityTypes` in Info.plist

**Model not loading**
- Check model file exists in `Documents/Models/`
- Verify GGUF format compatibility
- Check memory (7B model needs ~6GB RAM)

**WebSocket disconnects**
- Check server WebSocket endpoint
- Verify token validity
- Check network connectivity

### Debugging

Enable debug logging:
```swift
// In AppDelegate
Logger.level = .debug
```

View logs in Console.app or Xcode console.

## Architecture Decisions

### Why SwiftUI + Swift Concurrency?
- Native performance, declarative UI
- Structured concurrency for async flows
- Actor isolation for thread safety

### Why llama.cpp over Core ML?
- Larger model support (up to 13B params)
- Metal GPU acceleration
- Quantization support (Q4_K_M, Q5_K_M, Q8_0)
- Active community updates

### Why Piper TTS?
- Fully offline, no API costs
- High-quality multilingual voices
- Fast inference on CPU
- MIT license

### Why WebSocket over SSE?
- True bidirectional streaming
- Lower latency for voice
- Binary message support
- Automatic reconnection

## License

MIT License - See LICENSE file for details.

## Contributing

1. Fork the repository
2. Create feature branch
3. Commit changes
4. Push to fork
5. Open Pull Request

## Support

- Documentation: https://github.com/jarvis-ios/docs
- Issues: https://github.com/jarvis-ios/issues
- Discussions: https://github.com/jarvis-ios/discussions