import 'package:flutter/painting.dart';

class AppPalette {
  const AppPalette(this.dark, {this.colorFriendly = false});
  final bool dark;
  final bool colorFriendly;

  Color get background => Color(dark ? 0xff000000 : 0xfff6f8fc);
  Color get card => Color(dark ? 0xff000000 : 0xffffffff);
  Color get border => Color(dark ? 0xff3a3a40 : 0xffdce3ee);
  Color get text => Color(dark ? 0xfff4f4f5 : 0xff17263f);

  Color folder(int index) {
    final colors = dark
        ? const [Color(0xff000000)]
        : colorFriendly
        ? const [
            Color(0xffe1efff),
            Color(0xffffe8d8),
            Color(0xffdcf3eb),
            Color(0xfff0e7ff),
          ]
        : const [
            Color(0xffe4ecff),
            Color(0xffe0f3ef),
            Color(0xffeee7ff),
            Color(0xffffecdf),
          ];
    return colors[index % colors.length];
  }

  Color folderAccent(int index) {
    final colors = colorFriendly
        ? dark
              ? const [
                  Color(0xff70baff),
                  Color(0xffffae78),
                  Color(0xff70d2ae),
                  Color(0xffd2a8ff),
                ]
              : const [
                  Color(0xff005b96),
                  Color(0xffa33e00),
                  Color(0xff007a5e),
                  Color(0xff6842a6),
                ]
        : dark
        ? const [
            Color(0xffb8c3ff),
            Color(0xff83d8cc),
            Color(0xffd8bfff),
            Color(0xffffc99f),
          ]
        : const [
            Color(0xff4058c8),
            Color(0xff006e66),
            Color(0xff704bb7),
            Color(0xff995523),
          ];
    return colors[index % colors.length];
  }

  Color matchPair(int index) {
    final colors = colorFriendly
        ? dark
              ? const [
                  Color(0xff70baff),
                  Color(0xffffae78),
                  Color(0xff70d2ae),
                  Color(0xffd2a8ff),
                ]
              : const [
                  Color(0xff0072b2),
                  Color(0xffd55e00),
                  Color(0xff009e73),
                  Color(0xff8e5ea2),
                ]
        : dark
        ? const [
            Color(0xffb8c3ff),
            Color(0xffffc99f),
            Color(0xff83d8cc),
            Color(0xffd8bfff),
          ]
        : const [
            Color(0xff4058c8),
            Color(0xff995523),
            Color(0xff006e66),
            Color(0xff704bb7),
          ];
    return colors[index % colors.length];
  }
}
