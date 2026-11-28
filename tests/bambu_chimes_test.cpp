#include "../src/chimes/policy.h"
#include "../src/bambu_camera_controls.h"
#include <cassert>
using namespace Chimes;
int main() {
  Settings s;
  assert(s.valid() && !s.allows(-1) && !s.allows(0) && !s.allows(22 * 60));
  assert(s.allows(8 * 60) && s.allows(21 * 60 + 59));
  s.from = 600; s.until = 700;
  assert(!s.allows(600) && s.allows(700));
  s.from = s.until;
  assert(s.allows(-1));
  s.muted = 1;
  assert(!s.allows(800));
  Receiver r;
  const char *a = "12345678-0000-4000-8000-000000000001";
  const char *b = "12345678-0000-4000-8000-000000000002";
  assert(!r.accept(a, 1, 1010, 1000, 1));
  assert(r.accept(a, 2, 1010, 1000, 60));
  assert(!r.accept(a, 2, 1010, 1000, 90));
  assert(!r.accept(a, 3, 990, 1000, 100));
  assert(!r.accept(a, 3, 1010, 1000, 120));
  assert(!r.accept(a, 4, 1010, 1000, 17000));
  assert(!r.accept(b, 1, 1010, 1000, 18000));
  assert(r.accept(b, 2, 1010, 1000, 18010));
  assert(parse("finish") == Kind::finish && parse("alarm") == Kind::none);
  assert(BambuCameraControls::hit(false, false, 315, 13) == BambuCameraControls::mute);
  assert(BambuCameraControls::hit(true, true, 315, 13) == BambuCameraControls::none);
}
