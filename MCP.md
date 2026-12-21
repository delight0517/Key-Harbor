# Key Harbor MCP

Key Harbor includes a local MCP server using stdio. It lets an agent manage
profiles, keyboard rules, layers, connected devices and mouse wheel reversal.
It communicates with the running app using the current Windows user's local data
directory. No remote listener or API key is required.

## Connect a local agent

Install Key Harbor 0.4.0 or later. For Codex, run the following in PowerShell,
then start a new Codex session. Adjust the path if you installed elsewhere.

```powershell
codex mcp add key-harbor -- "$env:LOCALAPPDATA\Programs\KeyHarbor\app\KeyHarborMcp.exe"
codex mcp list
```

For another MCP client, use this executable as a **stdio** server. For clients
that accept a JSON configuration, replace the path with your actual absolute path.

```json
{
  "mcpServers": {
    "key-harbor": {
      "command": "C:\\Users\\YOUR_USER\\AppData\\Local\\Programs\\KeyHarbor\\app\\KeyHarborMcp.exe",
      "args": []
    }
  }
}
```

ChatGPT Team's hosted connectors cannot directly launch a local Windows stdio
process. Use Codex locally or a compatible local MCP client. A hosted connector
would require a separately secured remote service and a reachable Windows agent.
This project does not expose one.

## Example requests

- “Create a profile named Work and disable Left Ctrl. Map Caps Lock to Right Alt.”
- “Show my profiles, then enable vertical mouse wheel reversal.”
- “Set a layer trigger to RightCtrl and map H to Left on that layer.”
- “Start the Work profile globally and start it when Key Harbor opens.”

The agent should inspect `status` and `profiles_list`, create or select a
profile, set rules, and call `mapping_start` only when requested. Global scope
affects **all** keyboards. Device scope requires the optional, separately licensed
Interception components. Detection-only devices cannot provide device-specific
mapping. Editing a profile stops mapping and clears automatic startup; start it
again after editing. `mapping_stop` also clears automatic startup. Mouse reversal
remains independent of keyboard mapping while the app runs. Right Alt behavior
depends on the Windows keyboard layout. The app's emergency exit is Ctrl+Alt+F12.

The server exposes fixed operations only. It does not accept shell commands.
Profiles and settings are stored in `%LOCALAPPDATA%\KeyHarbor`. Hardware IDs
are not returned by device listing. An agent with access can change keyboard
behavior, so connect only trusted clients. Unsaved UI edits must be saved or
discarded before agent edits proceed.

## Development

Build the installer with `packaging/Build.ps1`. The build compiles the server
with the Windows .NET Framework compiler. Run the isolated integration test with
`./tests/TestMcp.ps1 -AutoHotkeyExe C:\path\to\AutoHotkey64.exe`.

## 한국어

Key Harbor 0.4.0 이상을 설치하고 위의 `codex mcp add` 명령으로 로컬 MCP를
등록한 다음 새 Codex 세션을 시작하세요. “업무 프로필을 만들고 왼쪽 Ctrl을
비활성화해 줘”처럼 요청할 수 있습니다. 프로필과 키 설정은 현재 Windows
사용자의 로컬 데이터에 저장됩니다.

전역 매핑은 모든 키보드에 적용됩니다. 장치별 매핑에는 별도 라이선스의
Interception 구성 요소가 필요합니다. 프로필 편집 시 매핑과 자동 시작이
중지되므로 적용하려면 다시 시작하세요. 마우스 반전은 앱 실행 중 별도로
동작합니다. 긴급 종료는 Ctrl+Alt+F12입니다.

ChatGPT Team의 호스팅 커넥터는 Windows의 로컬 stdio 서버를 직접 실행할 수
없습니다. 로컬 Codex 또는 호환 MCP 클라이언트를 사용하세요. 원격 서비스는
별도의 인증과 Windows 에이전트가 필요하며 이 프로젝트에는 포함되지 않습니다.
