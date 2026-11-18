package gx.system._internal;

/**
	The GPU memory this process uses, as the operating system counts it: every texture, buffer, render target and the
	driver's own allocations, padding included, where Graphaxe's texture ledger only sums the textures it made.

	Windows (WDDM, any graphics API): DXGI's `QueryVideoMemoryInfo` per adapter (each physical GPU once, though a virtual
	display can list it twice; the software rasterizer left out), summed over the adapters, local
	(dedicated) and non-local (shared system memory, which is where an integrated GPU keeps everything). `dxgi.dll` is
	loaded when first asked, so nothing links against it. Elsewhere it reports nothing yet: Vulkan's
	`VK_EXT_memory_budget`, Linux's DRM fdinfo and Metal's `currentAllocatedSize` are the equivalents.

	Reads are a kernel call each (microseconds), and are throttled: asked more often than every `MIN_INTERVAL` seconds,
	the last reading is returned.
**/
#if (cpp && windows)
@:cppFileCode('
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <dxgi1_4.h>

typedef HRESULT (WINAPI *GxCreateDxgiFactory1)(REFIID, void**);
static IDXGIFactory1* gxGpuMemoryFactory = nullptr;
static bool gxGpuMemoryTried = false;

// Sums this process\'s usage (and the local budget) over every adapter; false when DXGI 1.4 is not there
static bool gxGpuMemoryRead(double* local, double* shared, double* budget) {
	if (gxGpuMemoryFactory != nullptr && !gxGpuMemoryFactory->IsCurrent()) {
		// Adapters changed (a GPU added or removed): enumerate again
		gxGpuMemoryFactory->Release();
		gxGpuMemoryFactory = nullptr;
		gxGpuMemoryTried = false;
	}
	if (gxGpuMemoryFactory == nullptr) {
		if (gxGpuMemoryTried) return false;
		gxGpuMemoryTried = true;
		HMODULE dxgi = LoadLibraryW(L"dxgi.dll");
		if (dxgi == nullptr) return false;
		GxCreateDxgiFactory1 create = (GxCreateDxgiFactory1)GetProcAddress(dxgi, "CreateDXGIFactory1");
		if (create == nullptr || FAILED(create(__uuidof(IDXGIFactory1), (void**)&gxGpuMemoryFactory))) {
			gxGpuMemoryFactory = nullptr;
			return false;
		}
	}
	*local = 0; *shared = 0; *budget = 0;
	bool any = false;
	double busiest = -1;
	// One physical GPU can be listed more than once (a virtual display, such as a remote desktop driver, shows up as a
	// second adapter of the same hardware, under its own LUID, reporting the same usage): an adapter with the same
	// hardware ids and the same usage as one already counted is the same GPU. The software rasterizer (Basic Render
	// Driver) is skipped. The budget is that of the busiest adapter, since budgets do not add up.
	DXGI_ADAPTER_DESC1 seen[16];
	double seenUsage[16];
	UINT seenCount = 0;
	IDXGIAdapter1* adapter = nullptr;
	for (UINT i = 0; gxGpuMemoryFactory->EnumAdapters1(i, &adapter) != DXGI_ERROR_NOT_FOUND; i++) {
		DXGI_ADAPTER_DESC1 desc;
		bool skip = FAILED(adapter->GetDesc1(&desc)) || (desc.Flags & DXGI_ADAPTER_FLAG_SOFTWARE) != 0;
		IDXGIAdapter3* adapter3 = nullptr;
		if (!skip && SUCCEEDED(adapter->QueryInterface(__uuidof(IDXGIAdapter3), (void**)&adapter3))) {
			DXGI_QUERY_VIDEO_MEMORY_INFO localInfo, sharedInfo;
			bool hasLocal = SUCCEEDED(adapter3->QueryVideoMemoryInfo(0, DXGI_MEMORY_SEGMENT_GROUP_LOCAL, &localInfo));
			bool hasShared = SUCCEEDED(adapter3->QueryVideoMemoryInfo(0, DXGI_MEMORY_SEGMENT_GROUP_NON_LOCAL, &sharedInfo));
			double used = (hasLocal ? (double)localInfo.CurrentUsage : 0) + (hasShared ? (double)sharedInfo.CurrentUsage : 0);
			bool repeat = false;
			for (UINT k = 0; k < seenCount && !repeat; k++)
				repeat = seen[k].VendorId == desc.VendorId && seen[k].DeviceId == desc.DeviceId && seen[k].SubSysId == desc.SubSysId
					&& seen[k].Revision == desc.Revision && seenUsage[k] == used;
			if (!repeat) {
				if (seenCount < 16) { seen[seenCount] = desc; seenUsage[seenCount] = used; seenCount++; }
				if (hasLocal) {
					*local += (double)localInfo.CurrentUsage;
					if (used > busiest) { busiest = used; *budget = (double)localInfo.Budget; }
					any = true;
				}
				if (hasShared) {
					*shared += (double)sharedInfo.CurrentUsage;
					any = true;
				}
			}
			adapter3->Release();
		}
		adapter->Release();
	}
	return any;
}

// One line per adapter DXGI lists (none skipped): name, LUID, flags, the local and non-local usage of this process, budget
static int gxGpuMemoryDescribe(char* out, int size) {
	double a, b, c;
	if (!gxGpuMemoryRead(&a, &b, &c)) return 0;
	int written = 0;
	IDXGIAdapter1* adapter = nullptr;
	for (UINT i = 0; gxGpuMemoryFactory->EnumAdapters1(i, &adapter) != DXGI_ERROR_NOT_FOUND && written < size - 1; i++) {
		DXGI_ADAPTER_DESC1 desc;
		char name[128] = "?";
		double local = -1, shared = -1, budget = -1;
		if (SUCCEEDED(adapter->GetDesc1(&desc))) WideCharToMultiByte(CP_UTF8, 0, desc.Description, -1, name, sizeof(name), nullptr, nullptr);
		IDXGIAdapter3* adapter3 = nullptr;
		if (SUCCEEDED(adapter->QueryInterface(__uuidof(IDXGIAdapter3), (void**)&adapter3))) {
			DXGI_QUERY_VIDEO_MEMORY_INFO info;
			if (SUCCEEDED(adapter3->QueryVideoMemoryInfo(0, DXGI_MEMORY_SEGMENT_GROUP_LOCAL, &info))) { local = (double)info.CurrentUsage; budget = (double)info.Budget; }
			if (SUCCEEDED(adapter3->QueryVideoMemoryInfo(0, DXGI_MEMORY_SEGMENT_GROUP_NON_LOCAL, &info))) shared = (double)info.CurrentUsage;
			adapter3->Release();
		}
		written += snprintf(out + written, size - written, "%s (luid %08lx:%08lx, flags %u): local %.1f MB, shared %.1f MB, budget %.0f MB\\n",
			name, (unsigned long)desc.AdapterLuid.HighPart, (unsigned long)desc.AdapterLuid.LowPart, (unsigned)desc.Flags,
			local / 1048576.0, shared / 1048576.0, budget / 1048576.0);
		adapter->Release();
	}
	return written;
}
')
#end
class GpuMemory
{
	/** The shortest time between two reads (seconds); asked sooner, the last reading stands. **/
	public static inline final MIN_INTERVAL = 0.25;

	/** This process's GPU memory in the GPU's own memory (bytes), -1 when unknown. **/
	public static var dedicatedBytes(default, null):Float = -1;

	/** This process's GPU memory in shared system memory (bytes), -1 when unknown. **/
	public static var sharedBytes(default, null):Float = -1;

	/** How much of the busiest GPU's own memory the OS currently lets this process use (bytes), -1 when unknown. **/
	public static var budgetBytes(default, null):Float = -1;

	static var readAt:Float = -1e9;

	/** Brings the figures up to date (at most every `MIN_INTERVAL`); false when the platform doesn't report them. **/
	public static function refresh():Bool
	{
		#if (cpp && windows)
		var now = haxe.Timer.stamp();
		if (now - readAt < MIN_INTERVAL) return dedicatedBytes >= 0;
		readAt = now;
		var local:Float = 0, shared:Float = 0, budget:Float = 0;
		var ok:Bool = untyped __cpp__('gxGpuMemoryRead(&{0}, &{1}, &{2})', local, shared, budget);
		if (!ok)
		{
			dedicatedBytes = sharedBytes = budgetBytes = -1;
			return false;
		}
		dedicatedBytes = local;
		sharedBytes = shared;
		budgetBytes = budget;
		return true;
		#else
		return false;
		#end
	}

	/** Each adapter the OS lists, with this process's usage on it, one per line (for logs and test reports); "" when unknown. **/
	public static function describeAdapters():String
	{
		#if (cpp && windows)
		var text:String = "";
		untyped __cpp__('char buffer[4096]; int length = gxGpuMemoryDescribe(buffer, sizeof(buffer)); if (length > 0) {0} = ::String::create(buffer, length)', text);
		return text;
		#else
		return "";
		#end
	}

	/** Everything this process holds on the GPU, dedicated and shared (bytes), or -1 when unknown. **/
	public static function totalBytes():Float
	{
		return refresh() ? dedicatedBytes + sharedBytes : -1;
	}
}
