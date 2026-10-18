/// The 64-bit FNV-1a offset basis, `0xcbf29ce484222325`, made from its two
/// halves. A web build (the studio's live preview) cannot hold the literal;
/// on the VM the shift wraps to exactly the same bits, so every hash, and
/// every cache keyed by one, is unchanged.
final int fnvOffset = (0xcbf29ce4 << 32) | 0x84222325;

/// The 64-bit FNV-1a prime.
const int fnvPrime = 0x100000001b3;
