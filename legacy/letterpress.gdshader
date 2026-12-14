shader_type canvas_item;
render_mode unshaded;
uniform sampler2D sand : source_color, repeat_enable, filter_linear;
varying vec2 local;
void vertex() {
	local = VERTEX;
}
void fragment() {
	vec3 grain = texture(sand,local*vec2(0.00118,0.00177)+vec2(0.14,0.1)).rgb;
	float scratch = smoothstep(0.15,0.39,grain.g);
	float fine = fract(sin(dot(floor(local*1.37),vec2(22.7,8.3)))*8975.301);
	COLOR.rgb *= (0.73+grain.r*0.32+fine*0.104) * (0.67+0.33*scratch);
}
