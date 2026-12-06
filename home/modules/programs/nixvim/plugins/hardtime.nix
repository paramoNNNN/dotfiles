{ pkgs, ... }:
{
  programs.nixvim = {
    extraPlugins = [ pkgs.vimPlugins.hardtime-nvim ];

    extraConfigLuaPost = ''
      require("hardtime").setup({})
    '';
  };
}
