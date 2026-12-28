/// Measures of the friends' room pages (A13.5,
/// `docs/design/pastpin/oda_modu/`: Giris, Main, TGiris, TLobi).
abstract final class AppRoomSizes {
  /// Right column of both pages, and in a narrower window.
  static const double side = 415;
  static const double sideNarrow = 340;
  static const double sideNarrowBelow = 1200;
  static const double gap = 16;

  /// Windows lower than this are phones held sideways, whatever their width.
  static const double landscapeBelow = 500;

  /// Lobby window heights: lower than [lowBelow] everything is one step
  /// smaller, from [tallFrom] on one step larger.
  static const double lowBelow = 700;
  static const double tallFrom = 850;

  // ---- code boxes -----------------------------------------------------------
  static const double codeBox = 74;
  static const double codeBoxPhone = 64;
  static const double codeText = 58;
  static const double codeTextPhone = 50;
  static const double codeGap = 7;
  static const double codeCursorWidth = 7;
  static const double codeCursorShare = 0.68;
  static const double enter = 60;
  static const double enterPhone = 56;

  // ---- entry page -------------------------------------------------------------
  static const double create = 72;
  static const double createPhone = 64;
  static const double tileText = 17;
  static const double tilePhone = 52;
  static const double tileTextPhone = 16;
  static const double select = 58;
  static const double identityArea = 150;
  static const double identityAvatar = 232;
  static const double identityAvatarTall = 340;
  static const double identityTitle = 130;
  static const double identityField = 52;
  static const double identityPhoneAvatar = 52;
  static const double identityPhone = 70;

  // ---- lobby --------------------------------------------------------------------
  static const double logoBox = 52;
  static const double leave = 48;
  static const double leaf = 82;
  static const double leafLow = 64;
  static const double leafTall = 104;
  static const double leafPhone = 66;
  static const double leafGap = 6;
  static const double qr = 116;
  static const double share = 52;
  static const double sharePhone = 50;
  static const double qrButton = 58;
  static const double start = 84;
  static const double startLow = 64;
  static const double startTall = 100;
  static const double startPhone = 64;
  static const double settingsRow = 40;

  // ---- seats ----------------------------------------------------------------------
  static const int seats = 10;
  static const double seatGap = 10;
  static const double seatGapPhone = 7;
  static const double seatMin = 170;
  static const double seatMinLandscape = 120;
  static const double seatMinPhone = 104;

  /// Names with more characters are written smaller on a phone.
  static const int longName = 8;
  static const double seatFrame = 4;
  static const double seatFramePhone = 3;
  static const double seatTextEdge = 2;
  static const double seatDash = 3;
  static const double seatDashPhone = 2;
  static const double avatarOverlap = 8;
  static const double avatarDrop = 14;
  static const double avatarDropPhone = 4;
  static const double avatarTop = 14;
  static const double avatarTopPhone = 8;
  static const double check = 34;
  static const double checkPhone = 22;
  static const double mark = 26;
  static const double markPhone = 22;
  static const double plus = 44;
  static const double plusPhone = 26;

  /// Picture of somebody without a connection.
  static const double offlineOpacity = 0.45;

  // ---- windows over the page --------------------------------------------------------
  static const double optionsDialog = 1040;
  static const double qrDialog = 240;
  static const double confirmDialog = 460;
}
