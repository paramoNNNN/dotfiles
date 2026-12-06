{ pkgs, ... }:
{
  programs.nixvim.plugins = {
    which-key.settings.spec = [
      {
        __unkeyed-1 = [
          {
            __unkeyed-1 = "<leader>l";
            group = "LSP";
          }
          {
            __unkeyed-1 = "<leader>lr";
            __unkeyed-2 = "<Cmd>LspRestart<CR>";
            desc = "Restart";
          }
          {
            __unkeyed-1 = "<leader>li";
            __unkeyed-2 = "<Cmd>LspInfo<CR>";
            desc = "Info";
          }

          {
            __unkeyed-1 = "[d";
            __unkeyed-2 = {
              __raw = ''
                function()
                  vim.diagnostic.jump({ count = -1, severity = vim.diagnostic.severity.ERROR, float = true })
                end
              '';
            };
            desc = "Previous error";
          }
          {
            __unkeyed-1 = "]d";
            __unkeyed-2 = {
              __raw = ''
                function()
                  vim.diagnostic.jump({ count = 1, severity = vim.diagnostic.severity.ERROR, float = true })
                end
              '';
            };
            desc = "Next error";
          }
          {
            __unkeyed-1 = "[w";
            __unkeyed-2 = {
              __raw = ''
                function()
                  vim.diagnostic.jump({ count = -1, severity = vim.diagnostic.severity.WARN, float = true })
                end
              '';
            };
            desc = "Previous warning";
          }
          {
            __unkeyed-1 = "]w";
            __unkeyed-2 = {
              __raw = ''
                function()
                  vim.diagnostic.jump({ count = 1, severity = vim.diagnostic.severity.WARN, float = true })
                end
              '';
            };
            desc = "Next warning";
          }
          {
            __unkeyed-1 = "K";
            __unkeyed-2 = "<Cmd>lua vim.lsp.buf.hover()<CR>";
            desc = "View documentation";
          }
          {
            __unkeyed-1 = "<leader>ve";
            __unkeyed-2 = ''<Cmd>lua vim.diagnostic.open_float({ scope = "line" })<CR>'';
            desc = "View line diagnostics";
          }
          {
            __unkeyed-1 = "<leader>vrr";
            __unkeyed-2 = "<Cmd>Telescope lsp_references<CR>";
            desc = "View references";
          }
          {
            __unkeyed-1 = "<leader>vd";
            __unkeyed-2 = "<Cmd>Telescope lsp_definitions<CR>";
            desc = "View definitions";
          }
          {
            __unkeyed-1 = "<leader>vi";
            __unkeyed-2 = "<Cmd>Telescope lsp_implementations<CR>";
            desc = "View implementations";
          }
          {
            __unkeyed-1 = "<leader>vt";
            __unkeyed-2 = "<Cmd>Telescope lsp_type_definitions<CR>";
            desc = "View type definitions";
          }
          {
            __unkeyed-1 = "<leader>vca";
            __unkeyed-2 = "<Cmd>lua vim.lsp.buf.code_action()<CR>";
            desc = "View code actions";
          }
          {
            __unkeyed-1 = "<leader>vcc";
            __unkeyed-2 = "<Cmd>lua vim.lsp.buf.incoming_calls()<CR>";
            desc = "View incoming calls";
          }
          {
            __unkeyed-1 = "<leader>vrn";
            __unkeyed-2 = "<Cmd>lua vim.lsp.buf.rename()<CR>";
            desc = "Rename symbol";
          }
        ];
        mode = [ "n" ];
      }
    ];

    lsp = {
      enable = true;
      servers = {
        tsgo = {
          enable = true;
          package = pkgs.typescript;
          cmd = [
            "${pkgs.typescript}/bin/tsc"
            "--lsp"
            "--stdio"
          ];
        };
        # ts_ls.enable = true;
        nil_ls.enable = true;
        cssls.enable = true;
        html.enable = true;
        tailwindcss = {
          enable = true;
          package = pkgs.tailwindcss-language-server;
        };
        jsonls.enable = true;
        astro = {
          enable = true;
          package = pkgs.astro-language-server;
          cmd = [
            "${pkgs.astro-language-server}/bin/astro-ls"
            "--stdio"
          ];
          extraOptions.before_init.__raw = ''
            function(_, config)
              local tsdk = require("lspconfig.util").get_typescript_server_path(config.root_dir)
              if vim.fn.filereadable(tsdk .. "/typescript.js") == 0 then
                tsdk = "${pkgs.typescript_5}/lib/node_modules/typescript/lib"
              end
              config.init_options.typescript.tsdk = tsdk
            end
          '';
        };
        dockerls.enable = true;
        yamlls.enable = true;
        biome = {
          enable = true;
          packageFallback = true;
        };
        oxlint = {
          enable = true;
          packageFallback = true;
          settings.run = "onSave";
        };
        lua_ls = {
          enable = true;
          settings.telemetry.enable = false;
        };
      };
    };

  };
}
