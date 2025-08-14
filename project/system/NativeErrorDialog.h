#ifndef GX_NATIVE_ERROR_DIALOG_H
#define GX_NATIVE_ERROR_DIALOG_H
#include <string>

// Also callable by an isolated native test; no SDL or renderer lifetime dependency.
bool gx_show_error_dialog_utf8(const char *title, const char *summary, const char *details);
#ifndef GX_ERROR_DIALOG_STANDALONE
#include <hxcpp.h>
inline bool gx_show_error_dialog(::String title, ::String summary, ::String details) {
    return gx_show_error_dialog_utf8(title.utf8_str(), summary.utf8_str(), details.utf8_str());
}
#endif
#endif
