shader_type canvas_item;
render_mode unshaded;
uniform int screen_kind = 0;
void fragment() {
	vec2 p = UV;
	float edge = smoothstep(0.27,0.76,length((p-vec2(0.53,0.48))*vec2(0.86,1.0)));
	float f = edge*0.36;
	vec3 ink = vec3(0.014,0.035,0.054);
	if(screen_kind==1 || screen_kind==2) {
		float wash = 1.0-smoothstep(0.14,0.625,p.x+0.028*p.y);
		if(screen_kind==2) {
			wash = max(1.0-smoothstep(0.062,0.37,p.y+0.055*p.x),smoothstep(0.35,0.70,p.y));
		}
		f = clamp(max(f*1.42,wash*0.935+f*0.16),0.0,0.975);
		vec2 grid = fract(FRAGCOORD.xy/52.0);
		float mark = step(min(grid.x,grid.y),0.015)*0.027*wash;
		ink += wash*vec3(0.008,0.030,0.046)+mark;
	} else if(screen_kind==3) {
		f = 0.62+0.53*f;
	}
	COLOR = vec4(ink,f);
}
