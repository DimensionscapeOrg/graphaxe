package cases.rendering;
import gx.rendering.GeometryStream;
import lime.utils.Float32Array;
import utest.Assert;
import utest.Test;
class GeometryStreamTest extends Test {
    /** A shader may tell them apart, so they are compared bit for bit. */
    public function testSignedZeroAndNaNAreComparedByTheirBits():Void {
        var source=new Float32Array(8), stream=new GeometryStream();
        stream.update(source,8);
        source[2]=haxe.io.FPHelper.i32ToFloat(0x80000000);
        Assert.equals(1,stream.update(source,8)); Assert.equals(2,stream.dirtyStart);
        Assert.equals(0,stream.update(source,8));
        source[2]=0;
        Assert.equals(1,stream.update(source,8));
        source[2]=Math.NaN;
        Assert.equals(1,stream.update(source,8));
        Assert.equals(0,stream.update(source,8));
    }
    /** Two changes far apart are sent by themselves, and what lies between them isn't. */
    public function testChangesFarApartAreRangesOfTheirOwn():Void {
        var source=new Float32Array(10000), stream=new GeometryStream();
        stream.update(source,10000);
        Assert.equals(1,stream.ranges);
        source[5]=1; source[9]=1; source[6000]=1; source[9999]=1;
        Assert.equals(7,stream.update(source,10000));
        Assert.same([5,10,6000,6001,9999,10000],[for (range in 0...stream.ranges) for (edge in [stream.rangeStart(range),stream.rangeEnd(range)]) edge]);
        Assert.equals(5,stream.dirtyStart); Assert.equals(10000,stream.dirtyEnd);
        Assert.equals(0,stream.update(source,10000)); Assert.equals(0,stream.ranges);
        // Little between them costs less than another upload
        source[100]=2; source[300]=2;
        Assert.equals(201,stream.update(source,10000)); Assert.equals(1,stream.ranges);
    }
    /** Hundreds of sprites moving here and there don't make hundreds of uploads. */
    public function testRangesAreFew():Void {
        var source=new Float32Array(100000), stream=new GeometryStream();
        stream.update(source,100000);
        for (i in 0...100) source[i*1000]=1;
        var sent=stream.update(source,100000);
        Assert.equals(16,stream.ranges);
        Assert.equals(15+(99*1000-15*1000+1),sent);
        for (i in 0...100000) if (source[i]!=stream.data[i]) Assert.fail('float $i');
    }
    /** The source can be a part of another array, and another array each time. */
    public function testSourcesThatArePartsOfOthers():Void {
        var all=new Float32Array(300), stream=new GeometryStream();
        for (i in 0...300) all[i]=i;
        stream.update(all.subarray(100,200),100);
        Assert.equals(100,stream.data[0]); Assert.equals(199,stream.data[99]);
        Assert.equals(0,stream.update(all.subarray(100,200),100));
        Assert.equals(100,stream.update(all.subarray(101,201),100));
        Assert.equals(101,stream.data[0]);
        var other=new Float32Array(100); for (i in 0...100) other[i]=101+i; other[50]=0;
        Assert.equals(1,stream.update(other,100)); Assert.equals(50,stream.dirtyStart);
    }
    public function testDirtyIntervalsAndInvalidation():Void {
        var source = new Float32Array(64), stream = new GeometryStream();
        for (i in 0...64) source[i] = i;
        Assert.equals(32,stream.update(source,32)); Assert.isTrue(stream.storageChanged);
        var data = stream.data;
        Assert.equals(0,stream.update(source,32)); Assert.isFalse(stream.storageChanged);
        source[7] = 99; source[10] = 77;
        Assert.equals(4,stream.update(source,32)); Assert.equals(7,stream.dirtyStart); Assert.equals(11,stream.dirtyEnd);
        Assert.equals(1,stream.ranges);
        Assert.isTrue(data == stream.data);
        Assert.equals(0,stream.update(source,8));
        Assert.equals(8,stream.update(source,16)); Assert.equals(8,stream.dirtyStart);
        stream.invalidate(); Assert.equals(16,stream.update(source,16));
        Assert.equals(64,stream.update(source,64)); Assert.isTrue(stream.storageChanged);
        Assert.raises(function() stream.update(source,65));
    }
    public function testRandomSubmissionsMatchFullUploads():Void {
        for (size in [256, 20000]) {
            var stream = new GeometryStream(), source = new Float32Array(size), gpu = new Float32Array(size), wrong = 0, most = 0;
            var seed = 23;
            for (pass in 0...1000) {
                seed = (seed*1103+12345)&0xffffff;
                var count = seed%(size+1);
                for (j in 0...(pass%40)) { seed=(seed*1103+12345)&0xffffff; source[seed%size]=pass+j; }
                if (pass%31 == 0) { stream.invalidate(); for (i in 0...size) gpu[i]=0; }
                var told = stream.update(source,count), sent = 0;
                for (range in 0...stream.ranges) for (i in stream.rangeStart(range)...stream.rangeEnd(range)) { gpu[i]=source[i]; sent++; }
                if (sent != told) wrong++;
                if (stream.ranges > most) most = stream.ranges;
                for (i in 0...count) if (source[i] != gpu[i] || source[i] != stream.data[i]) wrong++;
            }
            Assert.equals(0,wrong,'$size floats');
            Assert.isTrue(size == 256 ? most == 1 : most == 16,'$most ranges');
        }
    }
}
