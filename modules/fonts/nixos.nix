{ pkgs, ... }:
{
  fonts = {
    packages = with pkgs; [
      noto-fonts
      noto-fonts-cjk-sans-static
      noto-fonts-cjk-serif-static
      noto-fonts-color-emoji
      noto-fonts-monochrome-emoji
      # for pdf view
      corefonts

      cascadia-code
      nerd-fonts.symbols-only
    ];

    enableDefaultPackages = false;
    fontconfig = {
      defaultFonts = {
        emoji = [ "Noto Emoji" ];
        # defaultFonts entries are strong peers, not an ordered fallback chain.
        # Keep only the primary font here; installed CJK fonts remain available
        # for missing glyphs without Chromium preferring them for ASCII.
        monospace = [ "Cascadia Code" ];
        sansSerif = [ "Noto Sans CJK SC" ];
        serif = [ "Noto Serif CJK SC" ];
      };
    };
  };
}
