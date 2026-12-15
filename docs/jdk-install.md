# JDK 설치 (맥미니)

## 권장 (sudo 불필요)

```bash
brew install openjdk@17
export JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home"
export PATH="$JAVA_HOME/bin:$PATH"
java -version
```

또는 `source scripts/java-env.sh`

`~/.zshrc`에도 위 `JAVA_HOME`/`PATH`를 넣어 두었습니다.

## temurin@17 cask (시스템 설치, sudo 필요)

```bash
brew install --cask temurin@17
export JAVA_HOME=$(/usr/libexec/java_home -v 17)
java -version
```

에이전트 환경에서는 cask 설치 시 `sudo` 암호 입력이 불가해 **openjdk@17 formula**로 대체합니다. JDK 17로 Android Gradle과 동일합니다.
