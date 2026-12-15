#!/usr/bin/env bash
# Android 빌드용 JDK
# brew cask temurin@17 은 sudo(시스템 pkg)가 필요해, 동일 메이저인 openjdk@17 formula를 씁니다.
export JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home"
export PATH="$JAVA_HOME/bin:$PATH"
java -version
