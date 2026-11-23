# GitHub Secrets Configuration for JARVIS iOS CI/CD

Configure these secrets in your GitHub repository: **Settings → Secrets and variables → Actions**

---

## 🔐 Required Secrets

### Apple Developer Certificates
| Secret Name | Description | How to Get |
|-------------|-------------|------------|
| `CERTIFICATES_P12` | Base64-encoded .p12 certificate file | Export from Keychain Access (login keychain → My Certificates → Right-click → Export) |
| `CERTIFICATES_PASSWORD` | Password for the .p12 file | The password you set when exporting the .p12 |
| `CODE_SIGN_IDENTITY` | Certificate name for signing | Exact name from Keychain (e.g., "iPhone Distribution: Your Name (TEAMID)") |

### Provisioning Profiles
| Secret Name | Description | How to Get |
|-------------|-------------|------------|
| `PROVISIONING_PROFILES` | Base64-encoded tar.gz of .mobileprovision files | `tar -czf profiles.tar.gz *.mobileprovision && base64 -i profiles.tar.gz` |
| `PROVISIONING_PROFILE_SPECIFIER` | Profile name for JARVIS app | Exact profile name from Apple Developer Portal (e.g., "JARVIS App Store Profile") |

### App Store Connect API
| Secret Name | Description | How to Get |
|-------------|-------------|------------|
| `APP_STORE_CONNECT_API_KEY` | Base64-encoded .p8 private key | App Store Connect → Users and Access → Keys → Generate API Key |
| `APP_STORE_CONNECT_ISSUER` | Key ID from App Store Connect | Key ID from the API Key page (e.g., `69a6de84-...`) |
| `APP_STORE_CONNECT_API_KEY_ID` | Key ID (same as issuer) | Same as `APP_STORE_CONNECT_ISSUER` |

### Apple Developer Account
| Secret Name | Description | Example |
|-------------|-------------|---------|
| `DEVELOPMENT_TEAM` | Team ID from Apple Developer | `ABC123DEFG` |
| `DEVELOPER_DIR` | Xcode path (usually default) | `/Applications/Xcode_15.3.app/Contents/Developer` |

---

## 📋 Setup Instructions

### 1. Export Certificates from Keychain
```bash
# Open Keychain Access → My Certificates
# Right-click "iPhone Distribution: Your Name (TEAMID)" → Export
# Save as .p12 with password
# Convert to base64:
base64 -i certificate.p12 | pbcopy
# Paste into CERTIFICATES_P12 secret
```

### 2. Export Provisioning Profiles
```bash
# Download profiles from Apple Developer Portal
# Create tar.gz and encode:
tar -czf profiles.tar.gz *.mobileprovision
base64 -i profiles.tar.gz | pbcopy
# Paste into PROVISIONING_PROFILES secret
```

### 3. Generate App Store Connect API Key
1. Go to [App Store Connect → Users and Access → Keys](https://appstoreconnect.apple.com/access/api)
2. Click **+** → Generate API Key
2. Name: "GitHub Actions CI"
3. Role: **App Manager** (or Admin)
3. Download the .p8 file
4. Note the **Key ID** (e.g., `ABC123DEFG`)
5. Encode to base64: `base64 -i AuthKey_ABC123DEFG.p8 | pbcopy`

---

## 🔧 GitHub Repository Setup

### 1. Push to GitHub
```bash
cd /home/aurevia_store1/JARVISiOS
git remote add origin https://github.com/YOUR_USERNAME/JARVISiOS.git
git branch -M main
git push -u origin main
```

### 2. Add Secrets in GitHub
Go to: **Settings → Secrets and variables → Actions → New repository secret**

Add each secret from the table above.

### 3. Enable GitHub Actions
Go to: **Actions → Enable Actions**

### 4. Trigger Build
```bash
git push origin main
# Or manually trigger from Actions tab → "Build iOS & Deploy to TestFlight" → Run workflow
```

---

## 📱 Testing on Your iPhone

### TestFlight (Recommended)
1. Build completes → Upload to TestFlight
2. Install **TestFlight** app on iPhone
3. Accept invite email or use invite link
3. Install JARVIS

### Ad-Hoc (Direct Install)
1. Download IPA from Actions artifacts
2. Install via **AltStore** or **Sideloadly**
3. Trust developer in Settings → General → VPN & Device Management

---

## 🔍 Troubleshooting

| Error | Solution |
|-------|----------|
| `No signing certificate found` | Check `CERTIFICATES_P12` and `CERTIFICATES_PASSWORD` |
| `Provisioning profile not found` | Check `PROVISIONING_PROFILES` and `PROVISIONING_PROFILE_SPECIFIER` |
| `Team ID mismatch` | Verify `DEVELOPMENT_TEAM` matches Apple Developer Team ID |
| `App ID mismatch` | Ensure Bundle ID in Xcode matches `com.jarvis.ios` |
| `Codesign failed` | Check certificate expiration, keychain access |

---

## 📱 Quick Test After Build

```bash
# Check if IPA was created
ls -la JARVISiOS/build/ipa/

# Verify IPA contents
unzip -l JARVISiOS/build/ipa/JARVISiOS.ipa | head -20
```

---

## 🔗 Useful Links

- [Apple Developer Portal](https://developer.apple.com/account/)
- [App Store Connect](https://appstoreconnect.apple.com/)
- [GitHub Actions iOS Docs](https://docs.github.com/actions/deployment/deploying-xcode-applications)
- [TestFlight Documentation](https://developer.apple.com/testflight/)
- [Fastlane Alternative](https://docs.fastlane.tools/) - For more complex deployments

---

**Need help?** Check the Actions logs for detailed error messages. Most issues are certificate/provisioning profile related.