#if sys
package gx.tools.build.internal;

import haxe.Json;
import haxe.io.Bytes;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import sys.net.Host;
import sys.net.Socket;

@:dox(hide)
class StaticFileServer
{
	private static inline final DEFAULT_HOST:String = "127.0.0.1";
	private static inline final DEFAULT_START_PORT:Int = 17355;
	private static inline final MAX_PORT_ATTEMPTS:Int = 32;
	private static inline final IDLE_TICK_TIMEOUT_SECONDS:Float = 1.0;

	public var rootDirectory(default, null):String;
	public var host(default, null):String;
	public var port(default, null):Int;

	private var customHandler:StaticFileRequest->Null<StaticFileResponse>;
	private var idleTick:Void->Void;
	private var idleTickSeconds:Float;
	private var server:Socket;
	private var rootNormalized:String;

	public function new(rootDirectory:String, ?host:String, ?preferredPort:Int, ?customHandler:StaticFileRequest->Null<StaticFileResponse>, ?idleTick:Void->Void,
			idleTickSeconds:Float = IDLE_TICK_TIMEOUT_SECONDS)
	{
		this.idleTickSeconds = idleTickSeconds;
		this.rootDirectory = PathTools.normalize(rootDirectory);
		this.host = host != null && host.length > 0 ? host : DEFAULT_HOST;
		this.customHandler = customHandler;
		this.idleTick = idleTick;
		this.port = bindAvailablePort(preferredPort != null ? preferredPort : DEFAULT_START_PORT);
		this.rootNormalized = PathTools.normalize(this.rootDirectory);
	}

	public function getRootUrl():String
	{
		return "http://" + host + ":" + port + "/";
	}

	public function getUrl(relativePath:String):String
	{
		var normalized = relativePath != null ? StringTools.replace(relativePath, "\\", "/") : "";
		if (normalized.length > 0 && StringTools.startsWith(normalized, "/")) normalized = normalized.substr(1);
		return getRootUrl() + normalized;
	}

	public function serve():Void
	{
		if (server == null) throw new BuildError("Static file server is not bound.");
		while (server != null)
		{
			var selection = Socket.select([server], [], [], idleTickSeconds);
			if (server == null) break;
			if (selection.read == null || selection.read.length == 0)
			{
				pumpIdleTick();
				continue;
			}

			try
			{
				var client = server.accept();
				// One stalled client must not wedge this single-threaded server.
				client.setTimeout(2.0);
				try
				{
					handleClient(client);
				}
				catch (_:Dynamic) {}
				try
				{
					client.close();
				}
				catch (_:Dynamic) {}
			}
			catch (_:Dynamic)
			{
				if (server == null) break;
			}
			pumpIdleTick();
		}
	}

	public function close():Void
	{
		if (server != null)
		{
			server.close();
			server = null;
		}
	}

	private function bindAvailablePort(startPort:Int):Int
	{
		var lastError:Dynamic = null;
		for (offset in 0...MAX_PORT_ATTEMPTS)
		{
			var attempt = startPort + offset;
			var socket = new Socket();
			try
			{
				socket.bind(new Host(host), attempt);
				socket.listen(8);
				server = socket;
				return attempt;
			}
			catch (error:Dynamic)
			{
				lastError = error;
				try socket.close() catch (_:Dynamic) {}
			}
		}

		throw new BuildError("Unable to bind profiler server near port " + startPort + ". " + Std.string(lastError));
	}

	private function handleClient(client:Socket):Void
	{
		var requestLine = client.input.readLine();
		if (requestLine == null || requestLine.length == 0) return;

		var parts = requestLine.split(" ");
		var method = parts.length > 0 ? parts[0].toUpperCase() : "GET";
		var rawTarget = parts.length > 1 ? parts[1] : "/";

		while (true)
		{
			var line = client.input.readLine();
			if (line == null || line.length == 0) break;
		}

		if (customHandler != null)
		{
			try
			{
				var customResponse = customHandler(new StaticFileRequest(method, rawTarget));
				if (customResponse != null)
				{
					writeStructuredResponse(client, customResponse, method == "HEAD");
					return;
				}
			}
			catch (error:Dynamic)
			{
				writeStructuredResponse(client, StaticFileResponse.text(500, "Internal Server Error", "Profiler server error: " + Std.string(error)), method == "HEAD");
				return;
			}
		}

		if (method != "GET" && method != "HEAD")
		{
			writeResponse(client, 405, "Method Not Allowed", "text/plain; charset=utf-8", Bytes.ofString("Method not allowed."), method == "HEAD");
			return;
		}

		var resolvedPath = resolvePath(rawTarget);
		if (resolvedPath == null || !FileSystem.exists(resolvedPath) || FileSystem.isDirectory(resolvedPath))
		{
			writeResponse(client, 404, "Not Found", "text/plain; charset=utf-8", Bytes.ofString("Not found."), method == "HEAD");
			return;
		}

		var body = File.getBytes(resolvedPath);
		writeResponse(client, 200, "OK", detectMimeType(resolvedPath), body, method == "HEAD");
	}

	private inline function pumpIdleTick():Void
	{
		if (idleTick != null) idleTick();
	}

	private static inline function writeStructuredResponse(client:Socket, response:StaticFileResponse, headOnly:Bool):Void
	{
		writeResponse(client, response.status, response.label, response.contentType, response.body != null ? response.body : Bytes.ofString(""), headOnly);
	}

	private function resolvePath(rawTarget:String):String
	{
		var target = rawTarget != null ? rawTarget : "/";
		var queryIndex = target.indexOf("?");
		if (queryIndex >= 0) target = target.substr(0, queryIndex);
		var hashIndex = target.indexOf("#");
		if (hashIndex >= 0) target = target.substr(0, hashIndex);
		target = decodeUrlPath(target);
		target = StringTools.replace(target, "\\", "/");
		while (StringTools.startsWith(target, "/")) target = target.substr(1);
		if (target.length == 0) target = "index.html";

		var candidate = PathTools.normalize(Path.join([rootDirectory, target]));
		if (!isWithinRoot(candidate)) return null;
		if (FileSystem.exists(candidate) && FileSystem.isDirectory(candidate))
		{
			var indexPath = PathTools.join(candidate, "index.html");
			return FileSystem.exists(indexPath) ? indexPath : null;
		}
		return candidate;
	}

	private inline function isWithinRoot(path:String):Bool
	{
		if (path == rootNormalized) return true;
		return StringTools.startsWith(path, rootNormalized + "/");
	}

	private static function writeResponse(client:Socket, status:Int, label:String, contentType:String, body:Bytes, headOnly:Bool):Void
	{
		var output = client.output;
		output.writeString("HTTP/1.1 " + status + " " + label + "\r\n");
		output.writeString("Content-Type: " + contentType + "\r\n");
		output.writeString("Content-Length: " + body.length + "\r\n");
		output.writeString("Cache-Control: no-store\r\n");
		output.writeString("Connection: close\r\n");
		output.writeString("\r\n");
		if (!headOnly) output.writeFullBytes(body, 0, body.length);
		output.flush();
	}

	private static function detectMimeType(path:String):String
	{
		var extension = Path.extension(path);
		if (extension == null) return "application/octet-stream";
		switch (extension.toLowerCase())
		{
			case "html", "htm":
				return "text/html; charset=utf-8";
			case "js":
				return "text/javascript; charset=utf-8";
			case "css":
				return "text/css; charset=utf-8";
			case "json", "ndjson":
				return "application/json; charset=utf-8";
			case "png":
				return "image/png";
			case "jpg", "jpeg":
				return "image/jpeg";
			case "gif":
				return "image/gif";
			case "svg":
				return "image/svg+xml";
			case "wav":
				return "audio/wav";
			case "ogg":
				return "audio/ogg";
			case "mp3":
				return "audio/mpeg";
			case "mp4":
				return "video/mp4";
			case "dds":
				return "application/octet-stream";
			default:
				return "application/octet-stream";
		}
	}

	private static function decodeUrlPath(path:String):String
	{
		try
		{
			return StringTools.urlDecode(StringTools.replace(path, "+", " "));
		}
		catch (_:Dynamic)
		{
			return path;
		}
	}
}

class StaticFileRequest
{
	public var method(default, null):String;
	public var rawTarget(default, null):String;
	public var path(default, null):String;
	public var query(default, null):Map<String, String>;

	public function new(method:String, rawTarget:String)
	{
		this.method = method != null ? method : "GET";
		this.rawTarget = rawTarget != null ? rawTarget : "/";
		query = [];

		var pathPart = this.rawTarget;
		var queryIndex = pathPart.indexOf("?");
		if (queryIndex >= 0)
		{
			var queryString = pathPart.substr(queryIndex + 1);
			pathPart = pathPart.substr(0, queryIndex);
			for (part in queryString.split("&"))
			{
				if (part == null || part.length == 0) continue;
				var pieces = part.split("=");
				var key = decodePart(pieces[0]);
				if (key == null || key.length == 0) continue;
				var value = pieces.length > 1 ? decodePart(pieces.slice(1).join("=")) : "";
				query.set(key, value);
			}
		}

		var hashIndex = pathPart.indexOf("#");
		if (hashIndex >= 0) pathPart = pathPart.substr(0, hashIndex);
		path = StringTools.replace(pathPart, "\\", "/");
	}

	private static function decodePart(value:String):String
	{
		if (value == null) return null;
		try
		{
			return StringTools.urlDecode(StringTools.replace(value, "+", " "));
		}
		catch (_:Dynamic)
		{
			return value;
		}
	}
}

class StaticFileResponse
{
	public var status(default, null):Int;
	public var label(default, null):String;
	public var contentType(default, null):String;
	public var body(default, null):Bytes;

	public function new(status:Int, label:String, contentType:String, body:Bytes)
	{
		this.status = status;
		this.label = label;
		this.contentType = contentType;
		this.body = body;
	}

	public static inline function text(status:Int, label:String, body:String):StaticFileResponse
	{
		return new StaticFileResponse(status, label, "text/plain; charset=utf-8", Bytes.ofString(body != null ? body : ""));
	}

	public static inline function json(payload:Dynamic):StaticFileResponse
	{
		return new StaticFileResponse(200, "OK", "application/json; charset=utf-8", Bytes.ofString(Json.stringify(payload)));
	}
}
#end
