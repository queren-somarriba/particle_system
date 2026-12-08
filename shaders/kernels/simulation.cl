#ifndef CL_TARGET_OPENCL_VERSION
    #define CL_TARGET_OPENCL_VERSION 200
#endif


/*********** STRUCTURES ***********/

typedef struct
{
	float4	gCenter;
	float4	mouse;
	float	viewProj[16];
	float	G;
	float	deltaTime;
	float	time;
	float	colorBlend;
	int		immortal;
	int		turbulence;
	int		gravity;
	int		cube;
	int		sphere;
	int		emitte;
	int		speedColor;
} __attribute__ ((aligned (16))) GpuSimulationState;

typedef struct
{
	float4	vel;
	float	mass;
	float	life;
	float	maxLife;
	int		alive;
} __attribute__ ((aligned (16))) GpuPhysicalParticle;

typedef struct
{
	float	vx, vy, vz;
	float	life;
	float	maxLife;
} PackedParticle;


/*********** FUNCTIONS ***********/

// Utils

inline float extract_random(__private unsigned int* seed)
{
	*seed += 0xe2211c97;
	unsigned int x = *seed;
	x ^= x >> 16;
	x *= 0x7feb352d;
	x ^= x >> 15;
	x *= 0x846ca68b;
	x ^= x >> 16;
	return (float)x / 4294967295.f; 
}

inline float hash(unsigned int n)
{
	n = (n << 13) ^ n;
	n = n * (n * n * 15731u + 789221u) + 1376312589u;
	return 1.f - (float)(n & 0x7fffffffu) / 1073741824.f;
}

inline float screenDistToCursor(float3 pos, __constant GpuSimulationState* state)
{
	float x = state->viewProj[0] * pos.x + state->viewProj[4] * pos.y
			+ state->viewProj[8] * pos.z + state->viewProj[12];
	float y = state->viewProj[1] * pos.x + state->viewProj[5] * pos.y
			+ state->viewProj[9] * pos.z + state->viewProj[13];
	float w = state->viewProj[3] * pos.x + state->viewProj[7] * pos.y
			+ state->viewProj[11] * pos.z + state->viewProj[15];

	if (w <= 1e-5f)
		return 1000.f;
	
	float2 d = (float2)(x / w, y / w) - state->mouse.xy;
	d.x *= state->mouse.z;
	
	return length(d);
}

// Turbulence

inline float valueNoise3D(float x, float y, float z)
{
	int ix = (int)floor(x);
	int iy = (int)floor(y);
	int iz = (int)floor(z);
	float fx = x - (float)ix;
	float fy = y - (float)iy;
	float fz = z - (float)iz;

	float ux = fx * fx * (3.f - 2.f * fx);
	float uy = fy * fy * (3.f - 2.f * fy);
	float uz = fz * fz * (3.f - 2.f * fz);

	unsigned int h000 = (ix + 0) * 1619 + (iy + 0) * 31337 + (iz + 0) * 6271;
	unsigned int h100 = (ix + 1) * 1619 + (iy + 0) * 31337 + (iz + 0) * 6271;
	unsigned int h010 = (ix + 0) * 1619 + (iy + 1) * 31337 + (iz + 0) * 6271;
	unsigned int h110 = (ix + 1) * 1619 + (iy + 1) * 31337 + (iz + 0) * 6271;
	unsigned int h001 = (ix + 0) * 1619 + (iy + 0) * 31337 + (iz + 1) * 6271;
	unsigned int h101 = (ix + 1) * 1619 + (iy + 0) * 31337 + (iz + 1) * 6271;
	unsigned int h011 = (ix + 0) * 1619 + (iy + 1) * 31337 + (iz + 1) * 6271;
	unsigned int h111 = (ix + 1) * 1619 + (iy + 1) * 31337 + (iz + 1) * 6271;

	float v000 = hash(h000); float v100 = hash(h100);
	float v010 = hash(h010); float v110 = hash(h110);
	float v001 = hash(h001); float v101 = hash(h101);
	float v011 = hash(h011); float v111 = hash(h111);

	return v000 + ux*(v100-v000)
		+ uy*(v010-v000)
		+ uz*(v001-v000)
		+ ux*uy*(v000-v100-v010+v110)
		+ uy*uz*(v000-v010-v001+v011)
		+ ux*uz*(v000-v100-v001+v101)
		+ ux*uy*uz*(-v000+v100+v010-v110+v001-v101-v011+v111);
}

inline float3 compute_turbulence(float3 pos, float time, float strength, float freq)
{
	float ax = valueNoise3D(pos.x * freq + 0.0f,  pos.y * freq + 17.3f, time * freq);
	float ay = valueNoise3D(pos.x * freq + 53.1f, pos.y * freq + 0.0f,  time * freq + 5.7f);
	float az = valueNoise3D(pos.x * freq + 91.7f, pos.z * freq + 33.2f, time * freq + 11.3f);
	return (float3)(ax * strength, ay * strength, az * strength);
}

// Init Shapes

inline void initCube(__private float3* pos,
						__private float3* color,
							__private GpuPhysicalParticle* physics,
								__constant GpuSimulationState* state, int id)
{
	unsigned int seed = id;
	*pos = (float3)(
				(extract_random(&seed) * 2.f - 1.f) * 0.5f,
				(extract_random(&seed) * 2.f - 1.f) * 0.5f,
				(extract_random(&seed) * 2.f - 1.f) * 0.5f
	);
	physics->vel.xyz = (float3)(0.f, 0.f, 0.f);
	physics->mass = 1.f;
	float3 gdir = state->gCenter.xyz - *pos;
	float gdist = length(gdir);
	physics->maxLife = 2.f + extract_random(&seed) * 4.f;
	physics->life = physics->maxLife;
	physics->alive = 1;
	*color = (float3)(gdist, 0.f, physics->maxLife - physics->life);
}

inline void initSphere(__private float3* pos,
							__private float3* color,
								__private GpuPhysicalParticle* physics,
									__constant GpuSimulationState* state,
										int id)
{
	unsigned int seed = id;
	float u = extract_random(&seed);
	float v = extract_random(&seed);
	float w = extract_random(&seed);

	float theta = u * 2.0f * M_PI_F;
	float phi = acos(2.0f * v - 1.0f);
	float r = cbrt(w) * 0.5f;

	*pos = (float3)(
			r * sin(phi) * cos(theta),
			r * sin(phi) * sin(theta),
			r * cos(phi)
	);

	physics->vel.xyz = (float3)(0.f, 0.f, 0.f);
	physics->mass = 1.f;
	float3 gdir = state->gCenter.xyz - *pos;
	float gdist = length(gdir);
	physics->maxLife = 2.f + extract_random(&seed) * 4.f;
	physics->life = physics->maxLife;
	physics->alive = 1;
	*color = (float3)(gdist, 0.f, physics->maxLife - physics->life);
}

// Emitter

inline 	void emitOne(__private float3* pos,
						__private float3* color,
							__private GpuPhysicalParticle* physics,
								__constant GpuSimulationState* state,
									int id)
{
	float time = state->time;
	unsigned int seed = id + (unsigned int)(time * 1000.0f);
	*pos = state->gCenter.xyz;
	physics->vel.xyz = (float3)(
		-0.05f + extract_random(&seed) * (0.05f - -0.05f),
		0.2f + extract_random(&seed) * (0.8f - 0.2f),
		-0.3f + extract_random(&seed) * (0.3f - -0.3f)
	);

	physics->vel.x = cos(time) + physics->vel.x;
	physics->vel.y = sin(time) + physics->vel.y;

	physics->maxLife = 2.f + extract_random(&seed) * (6.f - 2.f);
	physics->life = physics->maxLife;
	physics->mass = 1.f;
	physics->alive = 1;
	*color = (float3)(1.f, 0.8f, 0.2f);
}

// Physic

inline void PhysicUpdate(__private float3* pos,
							__private float3* color,
								__private GpuPhysicalParticle* physics,
									__constant GpuSimulationState* state)
{
	const float G = (state->gravity != 0 ? state->G : 0.f);
	const float softening = 0.5f;
	const float dampling = 0.995f;
	const float turbulenceStrength = 0.4f;
	const float turbulenceFreq = 1.5f;
	float3 vel = physics->vel.xyz;
	float life = physics->life;
	float maxLife = physics->maxLife;

	float3 dir = state->gCenter.xyz - *pos;
	float gDist = length(dir);
	if (gDist > 1e-5f)
	{
		float magnitude = G / (gDist * gDist + softening * softening);
		vel += fast_normalize(dir) * magnitude * state->deltaTime;
	}

	if (state->turbulence == 1)
	{
		float3 turb = compute_turbulence(*pos, state->time, turbulenceStrength, turbulenceFreq);
		vel += turb * state->deltaTime;
	}

	*pos += vel * state->deltaTime;
	vel *= dampling;

	float t = life / maxLife;
	float cursorDist = screenDistToCursor(*pos, state);
	float center_dist = 1.0f - cursorDist / (cursorDist + 1.0f);
	center_dist = center_dist * center_dist;
	
	color->x = t + center_dist;
	color->y = 0.0f + center_dist;
	color->z = (1.0f - t) + center_dist;
	
	physics->vel.xyz = vel;
	physics->life = life;
}

inline void computeSpeedColor(__private float3* color, float3 vel)
{
	float speed = length(vel);

	const float V_MAX = 5.0f;
	float t = clamp(speed / V_MAX, 0.0f, 1.0f);

	float3 color_slow = (float3)(0.5f, 0.0f, 1.0f);
	float3 color_fast = (float3)(1.0f, 0.5f, 0.0f);

	t = native_sqrt(t);
	*color = mix(color_slow, color_fast, t);
}

inline GpuPhysicalParticle loadParticle(__global PackedParticle* physics, int id)
{
	PackedParticle p = physics[id];
	GpuPhysicalParticle out;
	out.vel = (float4)(p.vx, p.vy, p.vz, 0.f);
	out.mass = 1.f;
	out.life = p.life;
	out.maxLife = p.maxLife;
	out.alive = (p.life > 0.f);
	return out;
}

inline void storeParticle(__global PackedParticle* physics, int id, GpuPhysicalParticle p)
{
	PackedParticle out;
	out.vx = p.vel.x;
	out.vy = p.vel.y;
	out.vz = p.vel.z;
	out.life = p.life;
	out.maxLife = p.maxLife;
	physics[id] = out;
}

inline uchar4 packColor(float3 c)
{
	return convert_uchar4_sat_rte((float4)(c * 255.f, 255.f));
}

/*********** KERNEL ***********/

__kernel void update_particles(__global float* vbo_data, 
								__global PackedParticle* physics,
									__constant GpuSimulationState* state)
{
	int id = get_global_id(0);

	int vbo_index = id * 4;
	float3 pos = (float3)(vbo_data[vbo_index], vbo_data[vbo_index + 1], vbo_data[vbo_index + 2]);
	float3 color = (float3)(0.f, 0.f, 0.f);
	GpuPhysicalParticle physic = loadParticle(physics, id);

	if (state->cube == 1)
		initCube(&pos, &color, &physic, state, id);

	if (state->sphere == 1)
		initSphere(&pos, &color, &physic, state, id);

	if (state->emitte && !physic.alive)
		emitOne(&pos, &color, &physic, state, id);

	else if (!physic.alive)
	{
		vbo_data[vbo_index] = 99999.f;
		return;
	}

	if (!state->immortal)
		physic.life -= state->deltaTime;
	if (physic.life <= 0.f)
	{
		physics[id].life = 0.f;
		vbo_data[vbo_index] = 99999.f;
		return;
	}

	PhysicUpdate(&pos, &color, &physic, state);
	storeParticle(physics, id, physic);

	float3 speedCol = color;
	computeSpeedColor(&speedCol, physic.vel.xyz);
	color = mix(color, speedCol, state->colorBlend);

	vbo_data[vbo_index + 0] = pos.x;
	vbo_data[vbo_index + 1] = pos.y;
	vbo_data[vbo_index + 2] = pos.z;
	((__global uchar4*)vbo_data)[vbo_index + 3] = packColor(color);
}