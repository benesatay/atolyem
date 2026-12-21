/// Önizlemenin Metal gölgelendiricileri. Çalışırken derlenir (`makeLibrary(source:)`): derleme ayrı Metal araç zincirini gerektirmez.
enum ToolpathShaders {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    // Bir çizgi parçası ekrana dönük bir şerit olarak çizilir; parçanın kesiti elips (genişlik × katman yüksekliği) sayılır
    // ve şeridin üstünde tüp gibi gölgelenir. Düzen: docs/memory-bank/plate-previews.md (Katman önizlemesi).

    struct ToolpathPoint {
        ushort x;
        ushort y;
        uchar width;
        uchar feature;
    };

    struct ToolpathUniforms {
        float4x4 viewProjection;
        float3 eye;
        float unit;
        float origin;
        uint hiddenFeatures;
        float pad0;
        float pad1;
    };

    struct LayerUniforms {
        float z;
        float height;
        float shade;
        float pad;
    };

    struct RibbonOut {
        float4 position [[position]];
        float4 color;
        float across;
    };

    static RibbonOut ribbon(uint vid, uint iid, const device ToolpathPoint *points, constant ToolpathUniforms &u,
                            constant LayerUniforms &layer, constant float4 *colors) {
        RibbonOut out;
        ToolpathPoint a = points[iid - 1], b = points[iid];
        uint feature = b.feature & 0x7f;
        if ((b.feature & 0x80) != 0 || (u.hiddenFeatures & (1u << feature)) != 0) {
            out.position = float4(2, 2, 2, 1);
            out.color = 0;
            out.across = 0;
            return out;
        }
        float z = layer.z - layer.height * 0.5;
        float3 pa = float3(float(a.x) * u.unit + u.origin, float(a.y) * u.unit + u.origin, z);
        float3 pb = float3(float(b.x) * u.unit + u.origin, float(b.y) * u.unit + u.origin, z);
        float3 along = pb - pa;
        float len = length(along);
        float3 d = len > 1e-5 ? along / len : float3(1, 0, 0);
        float3 view = normalize(u.eye - (pa + pb) * 0.5);
        float3 side = cross(d, view);
        side = length(side) > 1e-4 ? normalize(side) : normalize(cross(d, float3(0, 0, 1)));
        // Elips kesitin `side` yönündeki yarıçapı; yatay eksen genişlik, dikey eksen katman yüksekliği.
        float halfWidth = float(b.width) * 0.005, halfHeight = max(layer.height * 0.5, 0.02);
        float3 horizontal = normalize(cross(d, float3(0, 0, 1)));
        float c = dot(side, horizontal), s = side.z;
        float radius = 1.0 / sqrt((c * c) / (halfWidth * halfWidth) + (s * s) / (halfHeight * halfHeight));
        float sign = (vid & 1) ? 1.0 : -1.0;
        float3 base = (vid < 2) ? pa - d * radius * 0.5 : pb + d * radius * 0.5;
        out.position = u.viewProjection * float4(base + side * radius * sign, 1);
        float4 color = colors[feature];
        out.color = float4(color.rgb * layer.shade, color.a);
        out.across = sign;
        return out;
    }

    // Her parça altı köşe (iki üçgen); örneklemeli (instanced) çizimden ölçülerek hızlı çıktı.
    vertex RibbonOut toolpathVertex(uint vertexID [[vertex_id]],
                                    const device ToolpathPoint *points [[buffer(0)]],
                                    constant ToolpathUniforms &u [[buffer(1)]],
                                    constant LayerUniforms &layer [[buffer(2)]],
                                    constant float4 *colors [[buffer(3)]]) {
        const uint corners[6] = {0, 1, 2, 2, 1, 3};
        return ribbon(corners[vertexID % 6], vertexID / 6, points, u, layer, colors);
    }

    fragment float4 toolpathFragment(RibbonOut in [[stage_in]]) {
        float v = in.across;
        float light = 0.45 + 0.55 * sqrt(max(1.0 - v * v, 0.0));
        return float4(in.color.rgb * light, in.color.a);
    }

    struct BedOut {
        float4 position [[position]];
        float4 color;
    };

    vertex BedOut bedVertex(uint vid [[vertex_id]], const device float4 *vertices [[buffer(0)]],
                            constant ToolpathUniforms &u [[buffer(1)]], constant float4 &color [[buffer(2)]]) {
        BedOut out;
        out.position = u.viewProjection * float4(vertices[vid].xyz, 1);
        out.color = color;
        return out;
    }

    fragment float4 bedFragment(BedOut in [[stage_in]]) { return in.color; }
    """
}
