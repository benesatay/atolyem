/// Model önizlemesinin Metal gölgelendiricileri; `ToolpathShaders` gibi çalışırken derlenir.
enum ModelShaders {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct ModelUniforms {
        float4x4 viewProjection;
        float3 eye;
    };

    struct ModelOut {
        float4 position [[position]];
        float3 world;
    };

    vertex ModelOut modelVertex(uint vid [[vertex_id]], const device float3 *vertices [[buffer(0)]], constant ModelUniforms &u [[buffer(1)]]) {
        ModelOut out;
        out.world = vertices[vid];
        out.position = u.viewProjection * float4(out.world, 1);
        return out;
    }

    // Ağda normal yok; yüzey normali ekran türevlerinden çıkar ve göze çevrilir, ters sarılmış üçgen de aydınlanır.
    fragment float4 modelFragment(ModelOut in [[stage_in]], constant ModelUniforms &u [[buffer(1)]], constant float4 &color [[buffer(2)]]) {
        float3 normal = normalize(cross(dfdx(in.world), dfdy(in.world)));
        float3 view = normalize(u.eye - in.world);
        if (dot(normal, view) < 0) { normal = -normal; }
        float head = max(dot(normal, view), 0.0);
        float top = max(dot(normal, normalize(float3(0.3, -0.5, 1))), 0.0);
        float shine = pow(max(dot(reflect(-view, normal), view), 0.0), 24.0) * 0.12;
        return float4(color.rgb * (0.28 + 0.52 * head + 0.25 * top) + shine, 1);
    }

    struct BedOut {
        float4 position [[position]];
        float2 plane;
    };

    vertex BedOut modelBedVertex(uint vid [[vertex_id]], const device float4 *corners [[buffer(0)]], constant ModelUniforms &u [[buffer(1)]]) {
        BedOut out;
        out.plane = corners[vid].xy;
        out.position = u.viewProjection * corners[vid];
        return out;
    }

    // 10 mm'lik ızgara, her 50 mm'de biraz daha belirgin; çizgi kalınlığı uzaklıktan bağımsız bir piksel.
    fragment float4 modelBedFragment(BedOut in [[stage_in]]) {
        float2 fine = abs(fract(in.plane / 10 + 0.5) - 0.5) / fwidth(in.plane / 10);
        float2 coarse = abs(fract(in.plane / 50 + 0.5) - 0.5) / fwidth(in.plane / 50);
        float line = max(1 - min(min(fine.x, fine.y), 1.0), 1.6 * (1 - min(min(coarse.x, coarse.y), 1.0)));
        return float4(float3(0.30, 0.30, 0.32) + 0.07 * line, 1);
    }
    """
}
