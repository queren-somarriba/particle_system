#version 410 core

layout (location = 0) in vec3 p_position;
layout (location = 1) in vec4 p_color;

out vec3 Color;

uniform mat4 viewProj;

void main()
{
	Color = p_color.rgb;
	gl_Position = viewProj * vec4(p_position, 1.0);
}