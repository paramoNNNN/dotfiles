{ pkgs, ... }:
let
  web = {
    __unkeyed-1 = "oxfmt";
    __unkeyed-2 = "biome";
    __unkeyed-3 = "prettier";
    stop_after_first = true;
  };
in
{
  programs.nixvim.extraPackagesAfter = with pkgs; [
    oxfmt
    stylua
    shfmt
    nixfmt
    prettier
    isort
    black
  ];

  programs.nixvim.plugins.conform-nvim = {
    enable = true;
    settings = {
      formatters_by_ft = {
        lua = [ "stylua" ];
        nix = [ "nixfmt" ];
        python = [
          "isort"
          "black"
        ];
        json = web;
        jsonc = web;
        javascript = web;
        typescript = web;
        typescriptreact = web;
        javascriptreact = web;
        css = web;
        scss = [ "prettier" ];
        html = [ "prettier" ];
        yaml = [ "prettier" ];
        markdown = [ "prettier" ];
        fish = [ "fish_indent" ];
        sh = [ "shfmt" ];
        vue = [ "prettier" ];
        astro.__raw = ''
          function(bufnr)
            local filename = vim.api.nvim_buf_get_name(bufnr)
            if vim.fs.root(filename, { "node_modules/prettier-plugin-astro" }) then
              return { "prettier" }
            end
            return {}
          end
        '';
      };
      formatters = {
        oxfmt.require_cwd = true;
        biome.require_cwd = true;
      };
      default_format_opts.lsp_format = "fallback";
      format_on_save.__raw = ''
        function(bufnr)
          if vim.bo[bufnr].filetype == "astro" then
            local client = vim.lsp.get_clients({ bufnr = bufnr, name = "tailwindcss" })[1]
            local parser = client and vim.treesitter.get_parser(bufnr, "astro")
            local tree = parser and parser:parse()[1]
            if tree then
              local query = vim.treesitter.query.parse("astro", [[
                (attribute
                  (attribute_name) @_name
                  (quoted_attribute_value (attribute_value) @classes)
                  (#any-of? @_name "class" "class:list"))
              ]])
              local ranges, classes = {}, {}
              for id, node in query:iter_captures(tree:root(), bufnr) do
                if query.captures[id] == "classes" then
                  ranges[#ranges + 1] = { node:range() }
                  classes[#classes + 1] = vim.treesitter.get_node_text(node, bufnr)
                end
              end
              if #classes > 0 then
                local response = client:request_sync("@/tailwindCSS/sortSelection", {
                  uri = vim.uri_from_bufnr(bufnr),
                  classLists = classes,
                }, 1800, bufnr)
                local sorted = response and response.result and response.result.classLists
                if sorted then
                  for i = #ranges, 1, -1 do
                    if sorted[i] and sorted[i] ~= classes[i] then
                      local sr, sc, er, ec = unpack(ranges[i])
                      vim.api.nvim_buf_set_text(bufnr, sr, sc, er, ec, vim.split(sorted[i], "\n", { plain = true }))
                    end
                  end
                end
              end
            end
          end
          return { timeout_ms = 2000, lsp_format = "fallback" }
        end
      '';
    };
  };
}
