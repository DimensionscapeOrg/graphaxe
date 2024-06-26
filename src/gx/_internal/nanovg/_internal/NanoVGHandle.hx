package gx._internal.nanovg._internal;

#if cpp
typedef NanoVGHandle = cpp.RawPointer<cpp.Void>;
#else
typedef NanoVGHandle = Dynamic;
#end
