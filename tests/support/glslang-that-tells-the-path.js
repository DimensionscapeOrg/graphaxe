// Stands in for `@webgpu/glslang`: what it makes of a shader is the path of the file it was given.
module.exports = () => ({ compileGLSL: () => new Uint8Array(Buffer.from(process.argv[1])) });
