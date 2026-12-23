# jamesleetu/homebrew-tap 의 Casks/agent-village.rb 로 복사해서 쓴다.
# 릴리스마다 version 과 sha256 을 Release 워크플로 요약에 나온 값으로 바꾼다.
cask "agent-village" do
  version "0.1.5"
  sha256 "ea08b3083f1bebc9482faa06fb5de7fc7ad7250fe4819ad4196d88c5d50d9802"

  url "https://github.com/jamesleetu/agent-village/releases/download/v#{version}/AgentVillage-#{version}.dmg"
  name "AgentVillage"
  name "에이전트 마을"
  desc "Pixel village above the Dock that shows your AI coding agents at work"
  homepage "https://github.com/jamesleetu/agent-village"

  auto_updates true
  depends_on macos: :ventura

  app "AgentVillage.app"

  # 지우기 전에 ~/.claude/settings.json, ~/.codex/hooks.json 에서 마을 훅만 뺀다
  uninstall_preflight_steps do
    run "AgentVillage.app/Contents/MacOS/AgentVillage",
        base:           :appdir,
        args:           ["--uninstall-hooks"],
        must_succeed:   false,
        writable_paths: [".claude", ".codex"],
        writable_base:  :home
  end

  zap trash: [
    "~/Library/Application Support/AgentVillage",
    "~/Library/Preferences/com.jamesleetu.agentvillage.plist",
  ]
end
