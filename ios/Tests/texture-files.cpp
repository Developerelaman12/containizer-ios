// Checks dxmt_astc_cache.hpp on a computer: Tests/run.sh builds and runs this with an empty folder.
#include "dxmt_astc_cache.hpp"
#include <cassert>
#include <vector>

using namespace dxmt::astc_cache;

static uint64_t folder_bytes(State &s) {
  uint64_t total = 0;
  for (unsigned i = 0; i < 256; i++) {
    DIR *d = opendir(sub_folder(s, i).c_str());
    assert(d);
    while (dirent *e = readdir(d)) {
      struct stat st;
      if (e->d_name[0] != '.' && stat((sub_folder(s, i) + "/" + e->d_name).c_str(), &st) == 0)
        total += (uint64_t)st.st_size;
    }
    closedir(d);
  }
  return total;
}

static Key name(uint64_t i) {
  return {i << 56 | 99, i};
}

int main(int argc, char **argv) {
  assert(argc == 2);
  // Off unless it is asked for.
  {
    State off;
    start(off);
    uint8_t b[16];
    assert(!off.on && !load(off, {1, 2}, b, 16));
    store(off, {1, 2}, b, 16);
  }

  std::vector<uint8_t> game(64 * 64 * 16), packed(64 * 64 * 16), back(packed.size());
  for (size_t i = 0; i < game.size(); i++)
    game[i] = (uint8_t)(i * 31 + i / 7);
  for (size_t i = 0; i < packed.size(); i++)
    packed[i] = (uint8_t)(i * 13 + 5);

  // The same bytes give the same name; one other byte, kind or shape gives another.
  const Key k = key(game.data(), 64 * 16, 64, 64, 16, 3);
  const Key again = key(game.data(), 64 * 16, 64, 64, 16, 3);
  assert(k.a == again.a && k.b == again.b);
  game[12345] ^= 1;
  const Key changed = key(game.data(), 64 * 16, 64, 64, 16, 3);
  assert(changed.a != k.a && changed.b != k.b);
  game[12345] ^= 1;
  const Key kind = key(game.data(), 64 * 16, 64, 64, 16, 7);
  assert(kind.a != k.a || kind.b != k.b);
  const Key shape = key(game.data(), 128 * 16, 128, 32, 16, 3);
  assert(shape.a != k.a || shape.b != k.b);
  // Bytes between the rows do not count.
  std::vector<uint8_t> wide(64 * 40 * 16, 0xEE), tight(64 * 32 * 16);
  for (uint32_t r = 0; r < 64; r++) {
    memcpy(wide.data() + (size_t)r * 40 * 16, game.data() + (size_t)r * 32 * 16, 32 * 16);
    memcpy(tight.data() + (size_t)r * 32 * 16, game.data() + (size_t)r * 32 * 16, 32 * 16);
  }
  const Key padded = key(wide.data(), 40 * 16, 32, 64, 16, 3), plain = key(tight.data(), 32 * 16, 32, 64, 16, 3);
  assert(padded.a == plain.a && padded.b == plain.b);

  // What is stored comes back whole at the next start, and only under its name and size.
  {
    State s;
    start(s, argv[1], 1, true);
    assert(s.on && s.counted && !load(s, k, back.data(), back.size()));
    store(s, k, packed.data(), packed.size());
    assert(s.written_bytes == packed.size() && s.failed == 0);
  }
  {
    State s;
    start(s, argv[1], 1, true);
    assert(s.held == packed.size());
    assert(load(s, k, back.data(), back.size()) && back == packed);
    assert(!load(s, changed, back.data(), back.size()));
    assert(!load(s, k, back.data(), back.size() - 16));
    // A full folder takes no more.
    std::vector<uint8_t> large(1 << 20, 7);
    store(s, changed, large.data(), large.size());
    assert(s.failed == 1 && !load(s, changed, large.data(), large.size()));
  }

  // Over the limit the files used longest ago go, and half written ones always.
  {
    State s;
    start(s, argv[1], 64, true);
    std::vector<uint8_t> one(600 << 10, 1);
    for (uint64_t i = 0; i < 4; i++)
      store(s, name(i), one.data(), one.size());
    assert(s.failed == 0);
    FILE *f = fopen((path_of(s, {5, 5}) + ".0.new").c_str(), "w");
    assert(f);
    fputs("half", f);
    fclose(f);
    const struct timespec oldest[2] = {{1000, 0}, {1000, 0}}, old[2] = {{2000, 0}, {2000, 0}};
    assert(utimensat(AT_FDCWD, path_of(s, name(0)).c_str(), oldest, 0) == 0);
    assert(utimensat(AT_FDCWD, path_of(s, name(1)).c_str(), old, 0) == 0);
  }
  {
    State s;
    start(s, argv[1], 2, true); // 2.4 MB of pictures must go down to 1.5 MB
    std::vector<uint8_t> one(600 << 10);
    assert(!load(s, name(0), one.data(), one.size()) && !load(s, name(1), one.data(), one.size()));
    assert(load(s, name(2), one.data(), one.size()) && one[0] == 1 && one.back() == 1);
    assert(load(s, name(3), one.data(), one.size()));
    assert(load(s, k, back.data(), back.size()) && back == packed);
    assert(access((path_of(s, {5, 5}) + ".0.new").c_str(), F_OK) != 0);
    assert(s.held == folder_bytes(s) && s.held <= (2u << 20) / 4 * 3);
  }
  puts("All checks passed");
}
