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
  static const double tilePhoneTall = 64;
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

  // ---- pins of the round's result (A13.6) ---------------------------------
  static const double pinLine = 2;
  static const double pinLineMine = 3;

  /// In line widths, as the map takes them (7 and 6 px on a 2 px line).
  static const double pinLineDash = 3.5;
  static const double pinLineGap = 3;
  static const double pinLeaderWidth = 2;
  static const double pinDotRadius = 4;
  static const double pinLabelBorder = 2;

  // ---- game, result, finish (A13.6: Geri, Oyun, Bekle, Sonuc, Bitis, T*) ---

  /// The last seconds, written in the marker's colour.
  static const int urgentSeconds = 10;

  /// "0:48" on the desktop's leaves.
  static const double clockBoard = 98;

  // Who has guessed.
  static const double face = 44;
  static const double faceSmall = 34;
  static const double facePhone = 38;
  static const double faceGap = 7;
  static const double faceGapPhone = 5;
  static const double faceRing = 3;
  static const double faceRingIdle = 2;
  static const double faceMark = 20;
  static const double faceMarkPhone = 17;
  static const double faceMarkOut = 4;
  static const double faceIdleOpacity = 0.55;
  static const double strip = 58;
  static const double stripPhone = 56;
  static const double stripWords = 76;

  // Waiting for the others.
  static const double sentFlap = 74;
  static const double sentFlapPhone = 48;
  static const double sentFlapAspect = 0.72;

  /// Phone with few people left: the year across the whole width.
  static const double sentBoardMin = 80;
  static const double sentBoardMax = 140;

  /// Title with place, "two people left" and the room around them (phone).
  static const double sentWords = 142;
  static const double sentPlace = 76;
  static const double waitTile = 62;
  static const double waitTileLow = 48;
  static const double waitTileMax = 84;
  static const double waitAvatar = 46;
  static const double waitAvatarLow = 34;
  static const double waitGap = 8;
  static const double waitMapMin = 130;

  // Result.
  static const double roundCard = 72;
  static const double roundCardLow = 58;
  static const double roundBars = 112;
  static const double roundFlapMin = 60;
  static const double roundFlapMax = 140;
  static const double roundFlapAspect = 0.62;
  static const double rankHeader = 34;
  static const double rankRow = 40;
  static const double rankRowMax = 88;
  static const double rankRowPhoneMax = 64;
  static const double rankNumber = 30;
  static const double rankNumberPhone = 24;
  static const double rankAvatar = 36;
  static const double rankAvatarPhone = 30;
  static const double rankMove = 34;
  static const double rankMovePhone = 30;
  static const double rankGain = 58;
  static const double rankGainPhone = 52;
  static const double rankTotal = 66;
  static const double rankTotalPhone = 56;
  static const double skip = 72;
  static const double skipLow = 54;
  static const double skipPhone = 58;
  static const double skipLandscape = 48;
  static const double answerCard = 430;
  static const double answerPhoto = 168;
  static const double answerPhotoHeight = 112;
  static const double answerPhotoLow = 132;
  static const double answerPhotoHeightLow = 88;

  /// The map's attribution stays readable under the cards over the map.
  static const double mapFoot = 34;
  static const double closest = 52;
  static const double closestAvatar = 38;
  static const double closestPhone = 40;
  static const double closestAvatarPhone = 28;
  static const double answerStrip = 76;
  static const double answerStripPhoto = 84;
  static const double answerStripPhotoHeight = 56;
  static const double resultMapPhone = 0.35;

  // Countdown.
  static const double countBoard = 372;
  static const double countBoardMax = 460;
  static const double countBoardAspect = 0.78;
  static const double countSplit = 5;
  static const double countTitle = 138;
  static const double countNumber = 104;
  static const double countWord = 42;
  static const double countSide = 40;
  static const double countGap = 56;
  static const double countCard = 178;
  static const double countCardShare = 0.244;
  static const double countCardMin = 100;
  static const double countCardMaxWidth = 240;
  static const double countCardMinWidth = 104;
  static const double countCardName = 34;

  // Finish. The podium is drawn for [podiumHeight] and scaled to its room.
  static const double podiumHeight = 512;
  static const double podiumHeightPhone = 366;
  static const double podiumMaxScale = 1.4;

  /// The phone's navy part (holes, title, podium) as designed; it may grow by
  /// [podiumMaxScalePhone] before the rows under it do.
  static const double finishStagePhone = 446;
  static const double podiumMaxScalePhone = 1.15;
  static const double podiumGap = 12;
  static const double podiumGapPhone = 6;
  static const double podiumSide = 34;
  static const double podiumSidePhone = 10;
  static const double podiumBlock = 380;
  static const double podiumNameMin = 17;
  static const double podiumScoreMin = 16;

  /// By rank.
  static const podiumBlockMinPhone = [98.0, 88.0, 80.0];
  static const double finishTitle = 44;
  static const double finishTitlePhone = 40;
  static const double finishRow = 52;
  static const double finishRowPhone = 46;
  static const double finishAvatar = 40;
  static const double finishAvatarPhone = 32;
  static const double finishButton = 56;
  static const double finishButtonPhone = 48;
  static const double finishShare = 52;
  static const double finishMain = 78;
  static const double finishMainLow = 62;
  static const double finishMainPhone = 60;
  static const double storiesDialog = 720;
  static const double storyPhoto = 200;
  static const double storyPhotoHeight = 134;
  static const double shareDialog = 420;
}
