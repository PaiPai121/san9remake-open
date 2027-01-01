shader_type canvas_item;

uniform sampler2D targets : filter_nearest, repeat_disable;
uniform int hovered = 0;

void fragment() {
	if (hovered > 0 && int(round(texture(targets, UV).r * 255.0)) == hovered) {
		COLOR.rgb = min(COLOR.rgb + vec3(0.18), vec3(1.0));
	}
}
