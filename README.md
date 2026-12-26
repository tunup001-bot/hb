# 한밤나는한방

파이어스톰 한밤 클라이언트용 월드 오브 워크래프트 애드온입니다.

## 설치와 업데이트

[GitHub Releases](https://github.com/tunup001-bot/hb/releases)의 ZIP을 받아
`HanbamNaneunHanbang` 폴더를 게임의 `Interface/AddOns`에 넣으세요.

GitHub 저장소를 지원하는 애드온 관리자(예를 들어 [instawow](https://github.com/layday/instawow))에서
이 저장소 URL을 등록해 업데이트할 수도 있습니다.
게임이 설치된 경로를 관리자의 대상 클라이언트로 지정하세요.
파이어스톰 경로가 자동으로 인식되지 않을 수 있습니다.
게임 실행 중에는 파일을 교체하지 말고 종료 후 업데이트하세요.

## 배포

1. Lua와 아이콘을 수정하고 TOC의 `## Version:` 값을 올립니다.
2. 변경 사항을 main에 푸시합니다.
3. GitHub Actions가 버전 태그와 설치용 ZIP이 있는 Release를 생성합니다.

같은 버전의 Release가 이미 있으면 다시 게시하지 않습니다.
로컬 ZIP은 `python scripts/package.py`로 만들 수 있습니다.

