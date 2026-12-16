<!-- pstack skills/create-verification-skill/references/unity.md (MIT, Copyright (c) 2026 Lauren Tan)를 옮겼다. 고지는 THIRD-PARTY-NOTICES.md. -->

# Unity 게임

겉면이 Unity 게임일 때 읽는다. 1절의 캐묻기에 Unity로 답하고, 만들 스킬의 띄우기·진단·몰기·증거·정리 절의 모양을 정한다. 아래 명령은 모두 Windows에서 Unity 6 프로젝트로 돌려 본 것이다. macOS 경로와 플레이어·웹 빌드 줄만 빼고. 만든 스킬은 4절에서 제 사본을 따로 증명한다.

## 에디터 찾기

버전은 `ProjectSettings/ProjectVersion.txt`에서 읽는다(`m_EditorVersion: 6000.4.12f1`). Unity Hub가 까는 자리:

- Windows: `C:/Program Files/Unity/Hub/Editor/<version>/Editor/Unity.exe`
- macOS: `/Applications/Unity/Hub/Editor/<version>/Unity.app/Contents/MacOS/Unity`

그 버전이 깔려 있지 않으면 보고하고 멈춘다. 다른 버전으로 프로젝트를 열면 업그레이드하고 다시 임포트한다.

## 떼어 놓기

한 프로젝트 폴더는 한 번에 에디터 하나만 열 수 있다. 에디터가 열고 있는 동안 `Temp/UnityLockfile`이 있고, 두 번째 배치 실행은 종료 코드 1로 바로 실패한다:

```text
Aborting batchmode due to fatal error:
It looks like another Unity instance is running with this project open.
```

사람이 자기 체크아웃에서 에디터를 열어 두었을 수 있으니 그것은 절대 몰지 않는다. 대신 프로젝트의 따로 된 git 워크트리를 몬다:

```sh
git -C <project> worktree add --detach <worktree> <ref>
```

새 워크트리에는 `Library/`가 없어서 첫 에디터 실행이 모든 자산을 임포트한다(작은 Unity 6 URP 프로젝트가 그 기계에서 처음에 3분 45초, 다음 새 워크트리는 약 2분. 큰 프로젝트는 훨씬 오래). 임포트는 먼저 오는 실행 안에서 일어나니, 그 실행에 긴 시간 제한을 주고 걸린 시간을 보고한다. 같은 워크트리의 다음 실행은 `Library/`를 다시 쓴다.

증거 폴더는 워크트리 밖에 둔다. `git worktree remove`가 그 안의 것을 모두 지운다. 게임이 이야기하는 로컬 서버는 고정 포트가 있다. 띄우기 전에 포트가 비었는지 본다.

에디터 PlayerPrefs는 폴더가 아니라 OS 사용자마다, `ProjectSettings/ProjectSettings.asset`의 `companyName`·`productName`을 키로 둔다. 워크트리 실행은 사람의 에디터와 같은 PlayerPrefs를 읽고 쓴다(Windows: 레지스트리 `HKCU\Software\Unity\UnityEditor\<company>\<product>`). 게임이 로그인, 플레이어 id, 저장을 거기에 두면 실행 전에 키를 내보내고 정리 때 들여온다:

```powershell
reg export "HKCU\Software\Unity\UnityEditor\<company>\<product>" "<evidence>/playerprefs-before.reg" /y
# cleanup: import only merges, so delete the key first or values the run added stay
reg delete "HKCU\Software\Unity\UnityEditor\<company>\<product>" /f
reg import "<evidence>/playerprefs-before.reg"
```

키가 없어 내보내기가 실패했으면 정리는 지우기만 한다.

## 띄우기와 몰기

`-nographics`는 그래픽 장치를 없앤다. 픽셀이 필요할 때는 빼 둔다. 여정에 필요한 것으로 길을 고른다:

| 길 | 쓸 때 | 명령 모양 |
| --- | --- | --- |
| 에디터 진입점 | 여정을 하고 `EditorApplication.Exit(code)`를 부르는 static 메서드가 이미 있다(스모크 테스트, 스냅샷 도구). 그 종료 코드가 실행의 것이다. 편집 모드에서 돌아 씬을 플레이할 수 없다. | `Unity.exe -batchmode -projectPath <wt> -executeMethod <Ns.Class.Method> -logFile <evidence>/run.log` |
| Play Mode 테스트 | 여정에 진짜 씬이 돌아야 한다: `Update`, 코루틴, 입력, 프레임마다 오는 네트워크 메시지. `Packages/manifest.json`에 `com.unity.test-framework`가 있어야 한다. | `Unity.exe -batchmode -projectPath <wt> -runTests -testPlatform PlayMode -testFilter <Class.Method> -testResults <evidence>/results.xml -logFile <evidence>/run.log` |
| 플레이어 빌드 | 바뀐 것이 빌드한 플레이어에서만 보인다(플랫폼 define, 스트리핑, 빌드 설정). 프로젝트의 빌드 메서드로 빌드하고 플레이어를 `-logFile`로 돌린다. | 프로젝트마다 |
| 웹 빌드 | 게임이 브라우저로 나간다. 빌드를 띄워 1절의 웹 방법(브라우저·CDP)으로 몬다. | 프로젝트마다 |

`-runTests`와 `-quit`를 같이 주지 않는다. 테스트 러너가 스스로 끝난다. 모든 테스트가 통과하면 0, 하나라도 실패하면 2. 몰기 테스트에 `[UnityTest, Timeout(<ms>)]`를 붙여 끝나지 않는 기다림이 실행을 멈춰 세우지 않고 실패하게 한다. 에디터는 `Start-Process -PassThru`로 띄워 id를 적고, `WaitForExit(<ms>)` 뒤 `ExitCode`를 읽는다.

프로젝트에 그 여정의 테스트가 없으면 만든 스킬이 검증용 비계로 하나 준다. 실행 전에 워크트리의 `Assets/`에 복사하고 정리 때 지우는 폴더다. 돌려 본 모양:

```json
{
    "name": "VerifyDrive",
    "references": ["UnityEngine.TestRunner", "UnityEditor.TestRunner", "UnityEngine.UI", "Unity.InputSystem"],
    "overrideReferences": true,
    "precompiledReferences": ["nunit.framework.dll"],
    "autoReferenced": false,
    "defineConstraints": ["UNITY_INCLUDE_TESTS"]
}
```

테스트는 게임의 씬을 `EditorSceneManager.LoadSceneAsyncInPlayMode(path, new LoadSceneParameters())`로 불러서, 씬이 빌드 목록에 없어도 된다. 경로는 프로젝트가 아니라 환경 변수(`VERIFY_EVIDENCE`)에서 읽는다.

플레이어처럼 몬다. 컨트롤은 플레이어가 보는 것(버튼의 레이블 글, 이름 붙은 화면)으로 찾고, 컨트롤의 화면 위치에 Input System 포인터로 누른다. 그래야 클릭이 EventSystem 레이캐스트와 버튼의 interactable 상태를 거친다. `button.onClick.Invoke()`, 모델 setter, 메시지 핸들러를 부르지 않는다. 플레이어가 거치는 것을 건너뛴다.

배치 모드에는 포커스 받은 창이 없고, Input System은 기본으로 포커스 없는 포인터 장치를 끄고 그 이벤트를 버린다. 입력을 넣기 전에 둘 다 정한다:

```csharp
InputSystem.settings.backgroundBehavior = InputSettings.BackgroundBehavior.IgnoreFocus;
InputSystem.settings.editorInputBehaviorInPlayMode = InputSettings.EditorInputBehaviorInPlayMode.AllDeviceInputAlwaysGoesToGameView;
Mouse mouse = InputSystem.AddDevice<Mouse>("VerifyMouse");
Vector2 point = RectTransformUtility.WorldToScreenPoint(null, rect.TransformPoint(rect.rect.center)); // overlay canvas: null camera
InputSystem.QueueStateEvent(mouse, new MouseState { position = point });                                // move, then yield 2 frames
InputSystem.QueueStateEvent(mouse, new MouseState { position = point }.WithButton(MouseButton.Left));  // press, yield 2 frames
InputSystem.QueueStateEvent(mouse, new MouseState { position = point });                                // release, yield 2 frames
```

배치 모드 화면은 640x480이다. 위치는 살아 있는 레이아웃에서 계산하고 박아 넣지 않는다.

## 증거

- 화면 PNG: 배치 모드는 프레임 끝에 닿지 않아 `yield return new WaitForEndOfFrame()`(과 그것이 필요한 `ScreenCapture`)이 멈춘다. 대신 메인 카메라를 `RenderTexture`에 그린다(`camera.targetTexture`, `camera.Render()`, `ReadPixels`, `EncodeToPNG`). 카메라는 Screen Space Overlay 캔버스를 그리지 않으니, 찍을 때만 루트 오버레이 캔버스마다 그 카메라로 `ScreenSpaceCamera`로 바꾸고, 레이아웃을 위해 한 프레임 기다리고, 찍고, 되돌린다. PNG 크기는 텍스처 크기가 정하고 640x480 화면과 상관없다.
- 로그: `-logFile <evidence>/run.log`, 절대 경로로. 테스트가 행동 전후의 상태를 고정 접두어로 `Debug.Log` 해서 로그만으로 무엇이 바뀌었는지 보이게 한다.
- 테스트 결과: `-testResults <evidence>/results.xml` (NUnit XML, 테스트마다 `result="Passed"`).
- 부수 효과: 플레이어가 한 행동에 대한 서버의 로그나 응답.

## 진단

읽기 전용, 몰 때마다 먼저:

- `m_EditorVersion`의 에디터가 있다.
- 워크트리에 `Temp/UnityLockfile`이 없다(에디터가 이미 열고 있다).
- 게임이 쓰는 포트마다 띄우기 전에 비어 있고, 띄운 뒤에는 네가 띄운 프로세스가 답한다(서버에 상태 엔드포인트가 있으면 그것). 듣고 있는 프로세스 id가 적어 둔 것인지 본다(`Get-NetTCPConnection -LocalPort <port> -State Listen`). `dotnet run` 같은 실행기는 서버를 자식으로 띄우니, 빌드한 서버를 바로 돌린다.
- 비계 폴더가 워크트리의 `Assets/`에 있다.

## 정리

띄울 때 적은 프로세스 id만 멈춘다(PowerShell의 `Start-Process -PassThru`가 id를 준다). 이름으로 죽이지 않는다. `Unity.exe`는 사람의 에디터일 수 있다. 배치 에디터 실행은 스스로 끝난다. 시간 제한을 넘겨 살아 있을 때만 멈춘다. PlayerPrefs를 되돌리고(키를 지운 뒤 저장한 파일을 들여온다), 워크트리를 지운다. 비계도 함께 지워진다(`git -C <project> worktree remove --force <worktree>`. `Library/`와 비계가 추적되지 않아 `--force`). 다음 실행을 위해 워크트리를 남기는 스킬은 대신 비계 폴더와 Unity가 옆에 만든 `.meta` 파일을 지운다. 증거 폴더는 남는다. 정리 뒤에 목록을 보여 증명한다.
