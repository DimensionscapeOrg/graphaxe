package cases.rendering;
import gx.rendering.GeometryStream;
import lime.utils.Float32Array;
import utest.Assert;
import utest.Test;
class GeometryStreamTest extends Test {
    public function testSignedZeroAndNaNStayConservative():Void {
        var source=new Float32Array(8), stream=new GeometryStream();
        stream.update(source,8);
        source[2]=haxe.io.FPHelper.i32ToFloat(0x80000000);
        Assert.equals(1,stream.update(source,8)); Assert.equals(2,stream.dirtyStart);
        source[2]=Math.NaN;
        Assert.equals(1,stream.update(source,8));
        Assert.equals(1,stream.update(source,8));
    }
    public function testDirtyIntervalsAndInvalidation():Void {
        var source = new Float32Array(64), stream = new GeometryStream();
        for (i in 0...64) source[i] = i;
        Assert.equals(32,stream.update(source,32)); Assert.isTrue(stream.storageChanged);
        var data = stream.data;
        Assert.equals(0,stream.update(source,32)); Assert.isFalse(stream.storageChanged);
        source[7] = 99; source[10] = 77;
        Assert.equals(4,stream.update(source,32)); Assert.equals(7,stream.dirtyStart); Assert.equals(11,stream.dirtyEnd);
        Assert.isTrue(data == stream.data);
        Assert.equals(0,stream.update(source,8));
        Assert.equals(8,stream.update(source,16)); Assert.equals(8,stream.dirtyStart);
        stream.invalidate(); Assert.equals(16,stream.update(source,16));
        Assert.equals(64,stream.update(source,64)); Assert.isTrue(stream.storageChanged);
        Assert.raises(function() stream.update(source,65));
    }
    public function testRandomSubmissionsMatchFullUploads():Void {
        var stream = new GeometryStream(), source = new Float32Array(256), gpu = new Float32Array(256);
        var seed = 23;
        for (pass in 0...1000) {
            seed = (seed*1103515245+12345)&0x7fffffff;
            var count = seed%257;
            for (j in 0...5) { seed=(seed*1103515245+12345)&0x7fffffff; source[seed%256]=pass+j; }
            if (pass%31 == 0) { stream.invalidate(); for (i in 0...256) gpu[i]=0; }
            stream.update(source,count);
            for (i in stream.dirtyStart...stream.dirtyEnd) gpu[i]=source[i];
            for (i in 0...count) Assert.equals(source[i],gpu[i]);
        }
    }
}
