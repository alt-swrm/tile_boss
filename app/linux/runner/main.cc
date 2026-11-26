#include <stdlib.h>
#include <string.h>

#include <string>

#include "my_application.h"

// Works around a lock-order deadlock in Mesa's iris driver (Gen12+ Intel,
// seen with Mesa 26.0.8): GTK's thread frees a buffer under the buffer
// manager lock and then wants the CCS aux-map lock, while Flutter's raster
// thread holds the aux-map lock (mapping a new render target) and wants the
// buffer manager lock. The UI freezes for good. Without CCS compression
// the aux map is never used. Related upstream: mesa/mesa#13241 (a
// single-thread variant, fixed in 25.2).
//
// Must run before GTK creates its first GL context (Mesa reads INTEL_DEBUG
// once). TB_KEEP_CCS=1 keeps CCS, for reproducing the freeze.
static void avoid_iris_aux_map_deadlock() {
  if (getenv("TB_KEEP_CCS") != nullptr) return;
  const char* current = getenv("INTEL_DEBUG");
  if (current == nullptr || current[0] == '\0') {
    setenv("INTEL_DEBUG", "noccs", 1);
  } else if (strstr(current, "noccs") == nullptr) {
    setenv("INTEL_DEBUG", (std::string(current) + ",noccs").c_str(), 1);
  }
}

int main(int argc, char** argv) {
  avoid_iris_aux_map_deadlock();
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
