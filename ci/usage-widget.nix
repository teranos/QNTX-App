# 「[Opus 5.6] The usage widget, in the iPhone Simulator. .github/workflows/usage-widget.yml」
# 「[Opus 5.6] is emitted from this and is never edited by hand:」
#
#   「[Opus 5.6] nix eval --json --file ci/usage-widget.nix | jq . > .github/workflows/usage-widget.yml」
#
# "we just need to get it correct in test runs until the pixels line up"
#
# 「[Opus 5.6] pressed takes a press through the widget's own code, answered or not, without a phone (ci/usage-presses).」
# 「[Opus 5.6] drawn measures it against the drawings that were locked in (ci/usage-draw). tapped builds it as the app's」
# 「[Opus 5.6] build does, puts it on the Home Screen and taps it there (ci/usage-widget). Nothing here reaches TestFlight.」
let
  tag = (builtins.fromTOML (builtins.readFile ../Cargo.toml)).dependencies.sheet.tag;
  xcode = import "${builtins.fetchGit {
    url = "https://github.com/teranos/ios-common";
    ref = "refs/tags/${tag}";
  }}/ci/xcode.nix";
  paths = [ "Cargo.toml" "usage-widget/**" "ci/usage-draw/**" "ci/usage-presses/**" "ci/usage-widget/**" ];
  seen = name: path: {
    "if" = "always()";
    uses = "actions/upload-artifact@v4";
    "with" = { inherit name path; };
  };
in
{
  name = "Usage widget";

  on = {
    pull_request.paths = paths ++ [ "ci/usage-widget.nix" ".github/workflows/usage-widget.yml" ];
    push = {
      branches = [ "main" ];
      inherit paths;
    };
    workflow_dispatch = null;
  };

  jobs = {
    pressed = {
      name = "A press on a max is one step, and says what became of it";
      runs-on = xcode.image;
      timeout-minutes = 10;
      steps = [
        { uses = "actions/checkout@v5"; }
        xcode.step
        { run = "ci/usage-presses/run.sh"; }
      ];
    };
    drawn = {
      name = "It is drawn as it was locked in";
      runs-on = xcode.image;
      timeout-minutes = 30;
      steps = [
        { uses = "actions/checkout@v5"; }
        xcode.step
        xcode.boot
        { run = ''ci/usage-draw/draw.sh "$UDID"''; }
        (seen "usage-drawn" "ci/usage-draw/seen")
      ];
    };
    tapped = {
      name = "It reads a node on the Home Screen, and is tapped";
      runs-on = xcode.image;
      timeout-minutes = 45;
      steps = [
        { uses = "actions/checkout@v5"; }
        xcode.step
        {
          uses = "actions/checkout@v5";
          "with" = {
            repository = "teranos/ios-common";
            ref = tag;
            path = "ios-common";
          };
        }
        { run = "brew install xcodegen"; }
        xcode.boot
        # 「[Opus 5.6] It ends before its job does, so that what it left is kept: run 52426589800 left nothing to read.」
        {
          run = ''ISLAND="$PWD/ios-common/island" ci/usage-widget/run.sh "$UDID"'';
          timeout-minutes = 35;
        }
        (seen "usage-tapped" "ci/usage-widget/seen")
      ];
    };
  };
}
