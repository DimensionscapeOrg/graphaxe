package gx._internal.lime.input;

import gx.events.DragDropEvent;
import gx.events.DragDropFile;
import gx.events.FileDropEvent;

class DragDropTools
{
	public static function createDragDropEventFromNativePayload(payload:Dynamic):DragDropEvent
	{
		return new DragDropEvent(DragDropEvent.DROP, normalizeDroppedFiles(payload), null, null, [], payload);
	}

	public static function createFileDropEventFromNativePayload(payload:Dynamic):FileDropEvent
	{
		var files = normalizeDroppedFiles(payload);
		return new FileDropEvent(resolvePrimaryPathToken(files, payload), files, payload);
	}

	#if (js && html5)
	public static function createDragDropEventFromHtml5DataTransfer(dataTransfer:Dynamic):DragDropEvent
	{
		var files = normalizeDroppedFiles(dataTransfer != null ? Reflect.field(dataTransfer, "files") : null);
		var text = normalizeText(getDataTransferValue(dataTransfer, "text/plain"));
		var html = normalizeText(getDataTransferValue(dataTransfer, "text/html"));
		var uriList = parseUriList(getDataTransferValue(dataTransfer, "text/uri-list"));
		return new DragDropEvent(DragDropEvent.DROP, files, text, html, uriList, dataTransfer);
	}
	#end

	private static function normalizeDroppedFiles(payload:Dynamic):Array<DragDropFile>
	{
		var result:Array<DragDropFile> = [];
		if (payload == null) return result;

		if (Std.isOfType(payload, String))
		{
			var path:String = cast payload;
			if (path != null && path.length > 0)
			{
				result.push(new DragDropFile(extractFileName(path), path));
			}
			return result;
		}

		var listLength = getDynamicLength(payload);
		if (listLength > 0)
		{
			for (index in 0...listLength)
			{
				var entry = getDynamicIndex(payload, index);
				var file = createDragDropFile(entry);
				if (file != null) result.push(file);
			}
			return result;
		}

		var singleFile = createDragDropFile(payload);
		if (singleFile != null) result.push(singleFile);
		return result;
	}

	private static function createDragDropFile(payload:Dynamic):DragDropFile
	{
		if (payload == null) return null;
		if (Std.isOfType(payload, String))
		{
			var path:String = cast payload;
			if (path == null || path.length == 0) return null;
			return new DragDropFile(extractFileName(path), path, null, -1.0, -1.0, payload);
		}

		var path = normalizeText(Reflect.field(payload, "path"));
		if (path == null)
		{
			var relativePath = normalizeText(Reflect.field(payload, "webkitRelativePath"));
			if (relativePath != null) path = relativePath;
		}

		var name = normalizeText(Reflect.field(payload, "name"));
		if (name == null && path != null) name = extractFileName(path);

		var mimeType = normalizeText(Reflect.field(payload, "type"));
		var size = normalizeNumber(Reflect.field(payload, "size"));
		var lastModified = normalizeNumber(Reflect.field(payload, "lastModified"));

		if (name == null && path == null && mimeType == null && size < 0.0 && lastModified < 0.0)
		{
			return null;
		}

		return new DragDropFile(name, path, mimeType, size, lastModified, payload);
	}

	private static function resolvePrimaryPathToken(files:Array<DragDropFile>, payload:Dynamic):String
	{
		if (files != null && files.length > 0)
		{
			var primary = files[0];
			if (primary != null)
			{
				if (primary.path != null && primary.path.length > 0) return primary.path;
				if (primary.name != null && primary.name.length > 0) return primary.name;
			}
		}

		if (Std.isOfType(payload, String))
		{
			var path:String = cast payload;
			if (path != null && path.length > 0) return path;
		}

		return null;
	}

	private static function extractFileName(path:String):String
	{
		if (path == null || path.length == 0) return null;
		var slashIndex = path.lastIndexOf("/");
		var backslashIndex = path.lastIndexOf("\\");
		var splitIndex = slashIndex > backslashIndex ? slashIndex : backslashIndex;
		if (splitIndex >= 0 && splitIndex < path.length - 1) return path.substr(splitIndex + 1);
		return path;
	}

	private static function getDynamicLength(value:Dynamic):Int
	{
		if (value == null) return 0;
		var rawLength = Reflect.field(value, "length");
		if (rawLength == null) return 0;
		return Std.int(rawLength);
	}

	private static function getDynamicIndex(value:Dynamic, index:Int):Dynamic
	{
		return untyped value[index];
	}

	private static function normalizeNumber(value:Dynamic):Float
	{
		if (value == null) return -1.0;
		var parsed = Std.parseFloat(Std.string(value));
		return Math.isNaN(parsed) ? -1.0 : parsed;
	}

	private static function normalizeText(value:Dynamic):String
	{
		if (value == null) return null;
		var text = Std.string(value);
		return text.length > 0 ? text : null;
	}

	#if (js && html5)
	private static function getDataTransferValue(dataTransfer:Dynamic, format:String):String
	{
		if (dataTransfer == null) return null;
		var getData = Reflect.field(dataTransfer, "getData");
		if (getData == null) return null;

		try
		{
			return normalizeText(Reflect.callMethod(dataTransfer, getData, [format]));
		}
		catch (error:Dynamic)
		{
			return null;
		}
	}

	private static function parseUriList(value:String):Array<String>
	{
		var result:Array<String> = [];
		if (value == null || value.length == 0) return result;

		for (line in value.split("\n"))
		{
			var trimmed = StringTools.trim(line);
			if (trimmed.length == 0 || StringTools.startsWith(trimmed, "#")) continue;
			result.push(trimmed);
		}
		return result;
	}
	#end
}
