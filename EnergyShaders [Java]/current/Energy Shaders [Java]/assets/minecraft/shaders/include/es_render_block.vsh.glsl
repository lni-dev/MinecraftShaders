// es_render_block.vsh

#ifdef MULTIDRAW_TERRAIN
    layout(location = 4) in ivec3 ChunkPosition;
    layout(location = 5) in float ChunkVisibility;
    layout(location = 2) in ivec2 BufferStartOffsets;
#endif

struct VertexData {
    vec3 position;
    vec4 color;
    vec2 UV0;
    vec2 UV2;
};

#ifdef COMPRESSED_VERTEX_DATA
    uniform usamplerBuffer TerrainVertexBuffer;

    //                  Dear Mojang employee,
    // pwwwwease put these functions and the VertexData struct in a .glsl file <3
    //
    vec3 unpackPosition(int packed) {
        return vec3((packed & 0xFF) - 7, ((packed >> 8) & 0xFF) - 7, ((packed >> 16) & 0xFF) - 7) / 15.0f;
    }

    // unpackUnorm4x8 intrinsic requires OpenGL 4.0+, this "should" be lowered down to same gpu instructions as unpackUnorm4x8
    vec4 unpackUnorm(uint packed) {
        return vec4((packed & 0xFFu), ((packed >> 8u) & 0xFFu), ((packed >> 16u) & 0xFFu), ((packed >> 24u) & 0xFFu)) / 255.0f;
    }

    VertexData decodeVertex(usamplerBuffer vertexBuffer, ivec2 vertexBufferOffsets, int vertexID) {
        int faceID = vertexID >> 2; // gl_VertexIndex / 4
        int cornerID = vertexID & 3; // gl_VertexIndex % 4

        int startOffset = vertexBufferOffsets.x + faceID * PER_FACE_INCREMENT;

        uvec4 packedData1 = texelFetch(vertexBuffer, startOffset);
        uvec4 packedData2 = texelFetch(vertexBuffer, startOffset + 1);

        int posPacked = int(packedData1.x);
        uint colorPacked = packedData1.y;
        int bakedQuadIndex = int(packedData2.y);

        uint brightnessPacked = packedData1.z;
        uint brightnessShiftVal = 8u * uint(cornerID);
        uint brightnessUint = (brightnessPacked >> brightnessShiftVal) & 0xFFu;
        float brightness = brightnessUint / 255.0;

        int lightCoordIndex = startOffset + 3 + (cornerID >> 1);
        uint lightCoord01 = packedData1.w;
        uint lightCoord23 = packedData2.r;
        uint lightCoordUint = ((cornerID >> 1) == 1) ? lightCoord23 : lightCoord01;

        uint shiftVal = 16u * (uint(cornerID) & 1u);
        lightCoordUint = (lightCoordUint >> shiftVal) & 0xFFFFu;
        vec2 UV2 = unpackUnorm(lightCoordUint).xy;

        int bakedQuadBufferIndex = vertexBufferOffsets.y + (bakedQuadIndex * PER_BAKED_FACE_INCREMENT) + cornerID * PER_BAKED_FACE_VERTEX_INCREMENT;
        vec4 bakedPackedData1 = uintBitsToFloat(texelFetch(vertexBuffer, bakedQuadBufferIndex));
        float uv0V = uintBitsToFloat(texelFetch(vertexBuffer, bakedQuadBufferIndex + 1).r);

        vec3 position = unpackPosition(posPacked) + vec3(bakedPackedData1.x, bakedPackedData1.y, bakedPackedData1.z);
        vec4 color = vec4(unpackUnorm(colorPacked).yzw * brightness, 1.0f) ;
        vec2 UV0 = vec2(bakedPackedData1.w, uv0V);

        return VertexData(position, color, UV0, UV2);
    }
#else
    layout(location = 0) in vec3 Position;
    layout(location = 1) in vec4 Color;
    layout(location = 2) in vec2 UV0;
    layout(location = 3) in ivec2 UV2;
#endif

#include <minecraft:fog.glsl>
#include <minecraft:globals.glsl>
#ifdef CHUNK_SECTION_INSTEAD_OF_DYNAMIC_TRANSFORMS
    #include <minecraft:terrainglobals.glsl>
    #ifndef MULTIDRAW_TERRAIN
        #include <minecraft:chunksection.glsl>
    #endif
    #define ModelOffset ((ChunkPosition - CameraBlockPos) + CameraOffset)
#else
    #include <minecraft:dynamictransforms.glsl>
#endif
#include <minecraft:projection.glsl>

layout(location = 0) out vec4 vertexColor;
layout(location = 1) out vec4 overlayColor;
layout(location = 2) out vec2 texCoord0;
layout(location = 3) out vec2 texCoord2;
layout(location = 4) out vec3 inChunkPos;
layout(location = 5) out vec4 inWorldPos;
layout(location = 6) out vec4 inScreenPos;
layout(location = 7) out float projMat3x;
layout(location = 8) out vec4 normal;
layout(location = 9) out vec2 texCoordGlint;

void main() {
    #ifdef COMPRESSED_VERTEX_DATA
        VertexData vertexData = decodeVertex(TerrainVertexBuffer, BufferStartOffsets, gl_VertexIndex);
        vertexData.UV2 *= 255.0;
    #else
        VertexData vertexData = VertexData(Position, Color, UV0, UV2);
    #endif

    inChunkPos = vertexData.position;
    inWorldPos = vec4(vertexData.position + ModelOffset, 1.0);
    inScreenPos = ProjMat * ModelViewMat * inWorldPos;
    gl_Position = inScreenPos;

    vertexColor = vertexData.color;
    overlayColor = vec4(0.0, 0.0, 0.0, 1.0);
    texCoord0 = vertexData.UV0;
    texCoord2 = vertexData.UV2;
    projMat3x = ProjMat[3].x;
    normal = vec4(0.0, -1.0, 0.0, 0.0);
}
