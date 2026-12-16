#version 440
// Tints a layer toward one colour by an amount, as a rectangle of that colour at that opacity laid over it would,
// but only where the layer has paint: the colour goes in by the layer's own coverage (premultiplied alpha).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
	mat4 qt_Matrix;
	float qt_Opacity;
	vec4 tint;
	float amount;
};
layout(binding = 1) uniform sampler2D source;

void main()
{
	vec4 painted = texture(source, qt_TexCoord0);
	fragColor = vec4(mix(painted.rgb, tint.rgb * painted.a, amount), painted.a) * qt_Opacity;
}
