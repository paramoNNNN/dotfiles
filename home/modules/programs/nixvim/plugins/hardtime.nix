{ pkgs, ... }:
{
  programs.nixvim = {
    extraPlugins = [ pkgs.vimPlugins.hardtime-nvim ];

    extraConfigLuaPost = ''
      require("hardtime").setup({
        restricted_keys = {
          j = false,
          k = false,
          h = false,
          l = false,
        },
      })
    '';
  };
}
