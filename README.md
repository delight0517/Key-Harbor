# Key Harbor

Windows keyboard mapping and mouse scrolling utility built with AutoHotkey v2.
Configure mapping profiles, keyboard layers, Korean IME switching and vertical
or horizontal wheel reversal. Global mapping works without an Interception
driver. Device-specific mapping requires optional external components.

[한국어 안내](#한국어)

## AI agent integration

Key Harbor 0.4.0 includes a local stdio MCP server. See [MCP setup and examples](MCP.md)
for Codex configuration, supported operations, and ChatGPT Team limitations.

## Mouse scrolling

Open the Mouse tab to set wheel speed from 25% to 200%. The same multiplier
applies to vertical and horizontal wheel events. Each axis can be reversed
independently. Save applies the settings to all applications for the current
Windows user while Key Harbor is running. Settings are stored in
`%LOCALAPPDATA%\KeyHarbor\Settings.ini`. Restore defaults selects 100% and
turns both reversals off. Save to apply the restored values.

## Run from source

1. Install [AutoHotkey v2](https://www.autohotkey.com/) for Windows.
2. Run `app/Mapper.ahk` with AutoHotkey v2. Select a profile and start mapping.
3. Settings and profiles are stored under `%LOCALAPPDATA%\KeyHarbor`.

Drag an action button such as **Right Alt** onto a keyboard key to assign
that key. You can also drag between keys on the keyboard, or select a target
key and click an action button. Save the profile, then start mapping.
The effect of Right Alt on language switching depends on your Windows layout.

The virtual keyboard can be edited without connecting a keyboard. Choose
Basic, TKL, or Full-size under Layout, select a key, and pick a keycode category below.
The virtual profile stores the mapping locally. Starting global mapping
applies it to connected keyboards after permission is granted. Per-device
mapping requires the optional device components.

Click a virtual key, then press and release a physical key to assign it as
the output. Press Esc to cancel. Modifier combinations and extended scan codes
are recorded. Clicking an action or dragging it onto a key also assigns it.
Selecting a key pauses active mapping while editing. Capture uses a temporary
keyboard hook while the editor is focused. Windows secure attention sequences
and firmware-only Fn keys cannot be captured by this hook.

Use **Device → Add** to keep separate rules for each keyboard in a profile.
With AutoHotInterception and the Interception driver, starting mapping applies
each device's rules to its resolved keyboard ID. Raw Input identifies devices
for observation only and cannot block or replace their input. Global mapping
uses a Windows keyboard hook and applies the selected rules to all keyboards.
For global mapping select the virtual keyboard and explicitly allow it.
Device-specific rules require distinct, resolvable Interception handles.
The virtual keyboard and saved device rules remain editable while disconnected.

For optional device-specific mapping, obtain the appropriate licenses first.
The wrapper source is included. Place the separately licensed binaries in `app/Lib`,
including
`AutoHotInterception.dll` and `x64/interception.dll`. Install the driver
separately according to upstream instructions. Review [third-party terms](THIRD_PARTY.md).

## Build and test

On Windows x64, install .NET Framework 4.8 and Windows PowerShell. Supply a
locally installed AutoHotkey v2 x64 executable to build a local installer.

```powershell
./packaging/Build.ps1 -AutoHotkeyExe "C:\path\to\AutoHotkey64.exe"
./tests/Test.ps1 -AutoHotkeyExe "C:\path\to\AutoHotkey64.exe"
```

Builds are unsigned by default and are for local testing. The installer is
written to `artifacts/KeyHarbor-Setup.exe`. Review redistribution obligations
before publishing any binary. Test actual input, IME and installation on a
separate Windows test machine.

## Updates

The app checks GitHub for a newer release at each launch. The bottom-right
update button appears only when a newer release includes the installer.
Installations replace the canonical app directory and clean up recognized
older installation folders. Local profiles are preserved.

Installing updates requires a configured signing certificate thumbprint.
For a signed release, supply
`-ReleaseRepo OWNER/REPO -SigningThumbprint THUMBPRINT -SignTool PATH` to the
build script and optionally `-TimestampUrl URL`. Publish a version tag such
as `v0.3.3` with a signed `KeyHarbor-Setup.exe`. Update the application
version and certificate pin when appropriate. The updater checks the
Authenticode signature and pinned certificate before installation.

## License

Original code is MIT licensed. See [LICENSE](LICENSE) and
[THIRD_PARTY.md](THIRD_PARTY.md) for external component terms.

## 한국어

Key Harbor는 Windows 키 매핑과 마우스 스크롤 유틸리티입니다. 프로필,
키보드 레이어, 한글 IME 전환, 세로·가로 휠 반전을 지원합니다. 전역 매핑은
Interception 없이 사용할 수 있습니다. 장치별 매핑에는 별도 구성 요소가 필요합니다.

### 설치와 실행

Windows에 AutoHotkey v2를 설치하고 `app/Mapper.ahk`를 실행하세요.
프로필과 설정은 `%LOCALAPPDATA%\KeyHarbor`에 저장됩니다.
**Right Alt** 같은 동작 버튼을 키보드의 대상 키로 끌어 놓으세요.
키끼리 드래그하거나 대상 키를 선택한 뒤 동작 버튼을 눌러도 됩니다.
프로필을 저장하고 매핑을 시작하세요. Right Alt의 한영 전환 여부는
Windows 키보드 배열에 따라 달라집니다.
키보드를 연결하지 않고 가상 키보드에서 기본 또는 TKL 배열을 선택하고
또는 풀사이즈 배열을 선택하고 아래 분류별 키코드를 지정할 수 있습니다. 전역 매핑을 시작하면 허용 후
연결된 키보드에 적용됩니다. 장치별 매핑에는 별도 구성 요소가 필요합니다.
장치별 매핑은 라이선스를 확인한 후 AutoHotInterception의 v2 래퍼와
의존 파일을 `app/Lib`에 배치하고 드라이버를 별도로 설치하세요.
필요한 파일은 위 영문 안내를 참고하세요.

### 빌드와 테스트

Windows x64, .NET Framework 4.8, Windows PowerShell이 필요합니다.
위의 빌드 및 테스트 명령에 로컬 AutoHotkey v2 x64 실행 파일 경로를 넣으세요.
기본 빌드는 서명되지 않은 로컬 테스트용입니다. 실제 입력, IME, 설치와
제거는 별도 Windows 테스트 환경에서 확인하세요.

### 업데이트와 라이선스

앱은 실행할 때마다 새 GitHub 릴리스를 확인합니다. 새 설치 버전이 있으면
오른쪽 아래에 업데이트 버튼이 표시됩니다. 설치 시 기존 앱 폴더를 교체하고
확인된 이전 설치 폴더를 정리합니다. 로컬 프로필은 보존합니다.
업데이트 설치에는 서명 인증서 지문 설정이 필요합니다.
영문 안내의 빌드 옵션으로 서명하고 버전 태그와 서명된 설치 파일을
GitHub 릴리스에 게시하세요. 업데이트 시 서명과 지문을 확인합니다.
자체 코드는 MIT이며 외부 구성 요소는 [별도 라이선스](THIRD_PARTY.md)를 따릅니다.
