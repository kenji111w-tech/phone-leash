# 置き忘れ防止（PhoneLeash）

Apple Watch と iPhone の通信が切れたら、Apple Watch を震わせて知らせる試作品。

- Watch のアプリが5秒ごとに iPhone とつながっているかを確かめる（WatchConnectivity）。決めた回数続けて切れたら、震わせて画面を赤くする。つながり直したら止まる。
- 画面を下ろしても動かし続けるため、見守り中はワークアウト扱い（HealthKit の HKWorkoutSession）で動く。電池の減りは早くなる。
- 同じ Wi-Fi の中では、離れても通信が切れないことがある。

## 組み立て
Mac なしで GitHub Actions の Mac を使う。`project.yml`（XcodeGen）から Xcode のプロジェクトを作って組み立てる。
- いま：署名なしでシミュレーター向けに組み上がるかの確認（.github/workflows/build.yml）
- 次：Apple Developer Program の鍵を Secrets に入れて、TestFlight へ送る
