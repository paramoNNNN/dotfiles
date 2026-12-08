{
  private,
  config,
  pkgs,
  ...
}:
let
  editFile = pkgs.writeShellScript "lazygit-edit" ''
    filename=$1
    line_number=''${2:-1}

    if [ -n "''${NVIM:-}" ]; then
      # Escape the path as a Vimscript string for the RPC expression.
      escaped_filename=$(printf '%s' "$filename" | ${pkgs.gnused}/bin/sed "s/\x27/\x27\x27/g")
      exec nvim --server "$NVIM" --remote-expr "v:lua.lazygitOpenFile('$escaped_filename', $line_number)"
    else
      exec nvim "+$line_number" -- "$filename"
    fi
  '';
in
{
  programs.lazygit = {
    enable = true;
    package = pkgs.lazygit.overrideAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        # Drop arrow events before bindings, search, or text editors see them.
        substituteInPlace pkg/gocui/gui.go \
          --replace-fail 'func (g *Gui) handleEvent(ev *GocuiEvent) error {' 'func (g *Gui) handleEvent(ev *GocuiEvent) error {
          if ev.Type == eventKey {
            switch tcell.Key(ev.Key.KeyName()) {
            case tcell.KeyUp, tcell.KeyDown, tcell.KeyLeft, tcell.KeyRight:
              return nil
            }
          }'
      '';
    });
    settings = {
      keybinding = {
        universal = {
          prevItem = "<disabled>";
          nextItem = "<disabled>";
          prevBlock = "<disabled>";
          nextBlock = "<disabled>";
          rangeSelectUp = "<disabled>";
          rangeSelectDown = "<disabled>";
        };
        commits = {
          moveUpCommit = "K";
          moveDownCommit = "J";
        };
        main = {
          prevHunk = "h";
          nextHunk = "l";
        };
      };
      git = {
        diffRenderers = [
          {
            colorArg = "always";
            command = "delta --paging=never --${config.theme.variant}";
          }
        ];
        overrideGpg = true;
      };
      os = {
        edit = "${editFile} {{filename}}";
        editAtLine = "${editFile} {{filename}} {{line}}";
        open = "${editFile} {{filename}}";
        editInTerminal = true;
      };
      services = {
        "${private.workDomain}" = "gitlab:${private.workDomain}";
      };
    };
  };
}
