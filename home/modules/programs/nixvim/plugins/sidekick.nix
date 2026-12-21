{ config, pkgs, ... }:
let
  agyCmd =
    if pkgs.stdenv.hostPlatform.isDarwin then
      "${config.home.homeDirectory}/.local/bin/agy"
    else
      "agy";
in
{
  programs.nixvim = {
    extraPlugins = [ pkgs.vimPlugins.sidekick-nvim ];

    plugins.which-key.settings.spec = [
      {
        __unkeyed-1 = [
          {
            __unkeyed-1 = "<leader>a";
            group = "AI";
          }
          {
            __unkeyed-1 = "<leader>aa";
            __unkeyed-2.__raw = ''
              function()
                require("sidekick.cli").toggle({ filter = { installed = true }, focus = true })
              end
            '';
            desc = "Toggle AI chat";
          }
          {
            __unkeyed-1 = "<leader>ac";
            __unkeyed-2.__raw = ''
              function()
                require("sidekick.cli").toggle({ name = "codex", focus = true })
              end
            '';
            desc = "Toggle Codex chat";
          }
          {
            __unkeyed-1 = "<leader>ag";
            __unkeyed-2.__raw = ''
              function()
                require("sidekick.cli").toggle({ name = "agy", focus = true })
              end
            '';
            desc = "Toggle Agy chat";
          }
          {
            __unkeyed-1 = "<leader>as";
            __unkeyed-2.__raw = ''
              function()
                require("sidekick.cli").select({ filter = { installed = true }, focus = true })
              end
            '';
            desc = "Select AI CLI";
          }
          {
            __unkeyed-1 = "<leader>af";
            __unkeyed-2.__raw = ''
              function()
                require("sidekick.cli").send({ filter = { installed = true }, msg = "{file}", focus = true, submit = false })
              end
            '';
            desc = "Send file to AI";
          }
        ];
        mode = [ "n" ];
      }
      {
        __unkeyed-1 = [
          {
            __unkeyed-1 = "<leader>as";
            __unkeyed-2.__raw = ''
              function()
                require("sidekick.cli").send({ filter = { installed = true }, msg = "{selection}", focus = true, submit = false })
              end
            '';
            desc = "Send selection to AI";
          }
        ];
        mode = [ "x" ];
      }
    ];

    extraConfigLua = ''
      require("sidekick").setup({
        -- Only use Sidekick's CLI integration; Copilot NES is not needed.
        nes = { enabled = false },
        cli = {
          tools = {
            codex = {},
            agy = {
              cmd = { "${agyCmd}" },
              is_proc = "\\<agy\\>",
              continue = { "--continue" },
              resume = { "--resume" },
            },
          },
          win = {
            layout = "float",
            keys = {
              hide_ctrl_z = { "<c-z>", "hide", mode = "nt" },
            },
            float = {
              border = "rounded",
              width = 0.9,
              height = 0.85,
            },
          },
        },
      })
    '';
  };
}
