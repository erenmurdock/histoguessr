/// Avatar numbers and their images (A11.0a). The server stores only the
/// number (`profiles.avatar_id`, 1-12, CHECK in the database); the images
/// ship with the app (`assets/avatars/`, built by `tools/make_avatars.py`).
library;

const int avatarCount = 12;

/// The avatar shown when nobody chose one (guests, an unknown number).
const int defaultAvatarId = 1;

/// chest = head-and-shoulders crop (256 / 512 px); full = full body (512 px).
enum AvatarVariant { chest256, chest512, full512 }

/// All valid avatar numbers, in display order.
List<int> get avatarIds => [for (var i = 1; i <= avatarCount; i++) i];

bool isValidAvatarId(int? id) => id != null && id >= 1 && id <= avatarCount;

/// The asset path of an avatar; an invalid number falls back to
/// [defaultAvatarId].
String avatarAsset(int? id, AvatarVariant variant) {
  final n = (isValidAvatarId(id) ? id! : defaultAvatarId).toString().padLeft(
    2,
    '0',
  );
  return switch (variant) {
    AvatarVariant.chest256 => 'assets/avatars/avatar_${n}_256.webp',
    AvatarVariant.chest512 => 'assets/avatars/avatar_${n}_512.webp',
    AvatarVariant.full512 => 'assets/avatars/avatar_${n}_full_512.webp',
  };
}
