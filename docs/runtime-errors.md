# Runtime error presentation

Unhandled runtime failures still dispatch `UncaughtErrorEvent`, respect `handled`, log complete
exception/stack details, and fault/rethrow when not handled. `graphaxe_nonblocking_uncaught_errors`
still logs without opening a modal or faulting the runtime. Presentation is not error recovery.

On Windows C++, `System.reportError(summary, details, title)` opens native Win32 controls in a
bounded dialog. The summary wraps; read-only multiline details wrap and scroll; Copy Details
copies the complete Unicode details. Close, Escape and the title-bar close restore the modal
owner. The dialog uses the host font, not GX fonts, assets, renderer or SDL's auto-sizing message
box. It therefore also works before asset preload and after renderer failure. Size is capped to
the selected monitor's work area. Exception length cannot expand the window.

The runtime logs before opening the dialog. Direct callers of `System.reportError` should log
their details too. On other targets or if native creation fails, presentation uses a bounded,
wrapped summary through the existing host alert. Full scroll/copy presentation is currently
Windows C++ only; no new Lime dependency or change to general `System.alert` behavior is imposed.

The native sources are included declaratively through `project/system/Build.xml` when the
Windows C++ helper is used. Dependencies on the bridge header and implementation are explicit
so incremental builds relink changes. No native library installation or manifest is required.

`tests/native/ErrorDialogSmoke.cpp` builds with `GX_ERROR_DIALOG_STANDALONE`, the two native
implementation/test sources, and `user32.lib`/`gdi32.lib`. It runs without Lime/SDL/graphics,
checks modal ownership, work-area bounds, wrapping, scroll/read-only styles, long Unicode
details, both close paths, and writes a dialog-only capture to its working directory. It avoids
overwriting an occupied developer clipboard; actual clipboard copy is tested only when empty.
