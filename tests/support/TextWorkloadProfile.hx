package support;

import gx.text.TextField;
import gx.text.RichTextField;
import gx.text.TextFormat;
import gx.text.RichTextFormat;
import gx.text.BitmapFont;

/** Separate timing and exact hxcpp managed-allocation runs; initialized native app only. */
@:access(gx.text.TextField)
@:access(gx.text.RichTextField)
#if (cpp && HXCPP_TELEMETRY)
@:headerCode('
#include <hx/Telemetry.h>
static int gx_alloc_thread = -1;
static double gx_alloc_bytes = 0;
static double gx_alloc_count = 0;
static void gx_alloc_begin() {
    if (gx_alloc_thread < 0) gx_alloc_thread = __hxcpp_hxt_start_telemetry(true, true);
    else __hxcpp_hxt_ignore_allocs(-1);
    __hxcpp_hxt_stash_telemetry();
    __hxcpp_hxt_dump_telemetry(gx_alloc_thread);
}
static void gx_alloc_end() {
    __hxcpp_hxt_ignore_allocs(1);
    __hxcpp_hxt_stash_telemetry();
    TelemetryFrame *frame = __hxcpp_hxt_dump_telemetry(gx_alloc_thread);
    gx_alloc_bytes = gx_alloc_count = 0;
    if (!frame || !frame->allocation_data) return;
    std::vector<int> &data = *frame->allocation_data;
    for (size_t i = 0; i < data.size();) {
        int tag = data[i];
        if (tag == 0 && i+4 < data.size()) { gx_alloc_bytes += data[i+3]; gx_alloc_count++; i += 5; }
        else if (tag == 1) i += 2;
        else if (tag == 2 && i+3 < data.size()) { gx_alloc_bytes += data[i+3]; gx_alloc_count++; i += 4; }
        else break;
    }
}
')
#end
class TextWorkloadProfile {
    static inline var PASSES = 128;
    static inline var TIMING_PASSES = 2048;
    public static function run():Dynamic {
        var results:Array<Dynamic> = [], fields:Array<TextField> = [];
        var errors:Array<String> = [];
        try {
            var hud = new TextField(460,40,'SHIELDS 100 / ENERGY 100',new TextFormat('Arial',18)); fields.push(hud);
            var menu = new TextField(460,100,'GRAPHICS / AUDIO / CHAT / CONTROLS',new TextFormat('Arial',18)); fields.push(menu);
            var bitmap = new TextField(460,40,'SCORE 100',new TextFormat(BitmapFont.MINI,16)); fields.push(bitmap);
            var rich = new RichTextField(); fields.push(rich); rich.width=700; rich.height=240; rich.wordWrap=true;
            rich.defaultTextFormat=new RichTextFormat('Arial',20);
            rich.text='Player / AVATAR fi ffi e\u0301\nΕλληνικά / Русский\nשלום / مرحبا بالعالم';
            rich.setTextFormat(new RichTextFormat(null,null,0x65E5B0),0,6); rich.__flushVisualUpdate();
            var chat = new TextField(700,300,'',new TextFormat('Arial',20)); fields.push(chat); chat.wordWrap=true;
            var messages=['Player: AVATAR fi ffi e\u0301','Пилот: энергия и щиты','Παίκτης: ενέργεια','טייס: שלום עולם','طيار: مرحبا بالعالم'];
            function measure(name:String, work:Int->Void):Void {
                for (i in 0...16) work(i);
                var samples:Array<Float> = [];
                for (sample in 0...7) {
                    var start=gx.utils.TimeTools.nowSeconds();
                    for (i in 0...TIMING_PASSES) work(i);
                    samples.push((gx.utils.TimeTools.nowSeconds()-start)*1000000/TIMING_PASSES);
                }
                var bytes:Null<Float>=null, allocations:Null<Float>=null;
                #if (cpp && HXCPP_TELEMETRY)
                untyped __cpp__('gx_alloc_begin()');
                for (i in 0...PASSES) work(i);
                untyped __cpp__('gx_alloc_end()');
                bytes=untyped __cpp__('gx_alloc_bytes'); allocations=untyped __cpp__('gx_alloc_count');
                #end
                samples.sort(function(a,b) return a < b ? -1 : a > b ? 1 : 0);
                var median=samples[3];
                results.push({workload:name,timingUpdates:TIMING_PASSES,allocationUpdates:PASSES,medianMicroseconds:median,samplesMicroseconds:samples,
                    managedBytesPerUpdate:bytes != null ? bytes/PASSES : null,managedAllocationsPerUpdate:allocations != null ? allocations/PASSES : null,
                    estimatedManagedBytesPerSecond:bytes != null && median > 0 ? bytes/PASSES*1000000/median : null});
            }
            measure('hud-counter',function(i) hud.text='SHIELDS '+(i%100)+' / ENERGY '+(100-i%100));
            measure('bitmap-counter',function(i) bitmap.text='SCORE '+(100+i));
            measure('menu-switch',function(i) menu.text=i%2 == 0 ? 'GRAPHICS / ANTI ALIASING / RENDERER' : 'AUDIO / MUSIC / SOUND EFFECTS');
            var tint=new RichTextFormat(null,null,0);
            measure('rich-partial-paint',function(i) { tint.color=i%2 == 0 ? 0x89CFE5 : 0x65E5B0; rich.setTextFormat(tint,0,6); });
            measure('multilingual-chat-window',function(i) chat.text=messages[i%messages.length]+'\n'+messages[(i+1)%messages.length]+'\n'+messages[(i+2)%messages.length]);
            measure('multilingual-middle-edit',function(i) chat.text=messages[0]+'\n'+messages[i%messages.length]+'\n'+messages[4]);
        } catch (error:Dynamic) { errors.push(Std.string(error)); }
        for (field in fields) field.dispose();
        return {success:errors.length == 0,details:errors,workloads:results,
            allocationSource:#if (cpp && HXCPP_TELEMETRY) 'hxcpp allocation events on the UI thread; includes ephemeral managed objects, excludes native raster/driver/extern allocations' #else 'unavailable: compile HXCPP_TELEMETRY for allocation counts; heap deltas are not substituted' #end,
            note:'Warm CPU-only samples. Allocation events measured separately due to profiler overhead; bytes/sec is a throughput estimate, not observed gameplay FPS.'};
    }
}
