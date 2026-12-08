#include <exception>
#include <stdexcept>
#include <iostream>
#include <glad/glad.h>
#include <GLFW/glfw3.h>
#include <vector>
#include "camera.hpp"
#include <ctime>
#include <cstring>
#include "particle_system.hpp"
#include "InputHandler.hpp"
#include "mat4f.hpp"
#include "shader.hpp"
#include "VAO.hpp"
#include "VBO.hpp"
#include "renderer.hpp"
#include "cl.hpp"
#include <sstream>
#include <filesystem>
#include <unistd.h>

std::filesystem::path getExecutableDir()
{
	char buffer[4096];
	ssize_t len = ::readlink("/proc/self/exe", buffer, sizeof(buffer) - 1);
	if (len <= 0)
		throw std::runtime_error("Failed to resolve /proc/self/exe");

	buffer[len] = '\0';
	std::filesystem::path exePath(buffer);
	return std::filesystem::weakly_canonical(exePath).parent_path();
}

namespace
{

bool checkArgv(const char* argv)
	{
		if (!argv || argv[0] == '\0')
			return false;

		char* endPtr = nullptr;
		long value = std::strtol(argv, &endPtr, 10);

		if (endPtr == argv || *endPtr != '\0')
			return false;

		if (value <= 0 || value > 20000000)
			return false;

		return true;
	}

	void displayControls()
	{
		const std::string RESET = "\033[0m";
		const std::string BOLD  = "\033[1m";
		const std::string CYAN  = "\033[36m";
		const std::string GOLD  = "\033[33m";

		std::cout << GOLD << BOLD << "             🎆  PARTICLE SYSTEM  🎆" << RESET << "\n";
		std::cout << "--------------------------------------------------\n\n";

		std::cout << CYAN << BOLD << "[ CAMERA & NAVIGATION ]" << RESET << "\n";
		std::cout << "  • W / A / S / D     : Move camera (Horizontal plane)\n";
		std::cout << "  • Up / Down         : Move camera (Vertical axis)\n";

		std::cout << CYAN << BOLD << "[ SIMULATION CONTROLS ]" << RESET << "\n";
		std::cout << "  • Mouse Movement    : Gravity center follows the cursor (in dynamic mode)\n";
		std::cout << "  • Spacebar          : Toggle Gravity Center (On/Off)\n";
		std::cout << "  • Mouse Scroll      : Adjust Gravity Strength (+/-)\n";
		std::cout << "  • T (Hold)          : Inject Turbulence\n";
		std::cout << "  • E (Hold)          : Emit Continuous Particles\n\n";

		std::cout << CYAN << BOLD << "[ RENDU & MODES ]" << RESET << "\n";
		std::cout << "  • G                 : Toggle dynamic gravity center\n";
		std::cout << "  • C                 : Color Modes (Distance / Lifetime -> Velocity)\n";
		std::cout << "  • L                 : Toggle Particle Lifespan\n";
		std::cout << "  • R                 : Reset Shapes (Cube -> Sphere)\n\n";

		std::cout << "--------------------------------------------------\n";
		std::cout << "  • ESC               : Quit Application\n";
		std::cout << "--------------------------------------------------" << std::endl;
	}

	void setupGLObjects(psData& data)
	{
		data.vao.bind();
		data.vbo = std::make_unique<VBO>(nullptr,
			data.particle_number * 4 * sizeof(float), GL_DYNAMIC_DRAW);
		data.vao.linkAttrib(*data.vbo, 0, 3, GL_FLOAT, 4 * sizeof(float), (void*)0);
		data.vbo->bind();
		glVertexAttribPointer(1, 4, GL_UNSIGNED_BYTE, GL_TRUE, 4 * sizeof(float), (void*)(3 * sizeof(float)));
		glEnableVertexAttribArray(1);
		data.vao.unbind();
		data.vbo->unbind();

		data.shader = std::make_unique<Shader>("./shaders/Particle.vs", "./shaders/Particle.fs");
	}
}

int main(int argc, char** argv)
{
	if (argc != 2 || !checkArgv(argv[1]))
	{
		std::cerr << "Usage: ./particle_system <particle_number> (max particles = 20.000.000)" << std::endl;
		return 1;
	}

	try
	{
		AppState tmp = {};
		GLFWwindow* window = initWindow(tmp);
		if (!window)
			return 1;
		psData data = {};
		data.particle_number = std::stol(argv[1]);
		data.state.fbWidth = tmp.fbWidth;
		data.state.fbHeight = tmp.fbHeight;
		
		displayControls();

		setupGLObjects(data);

		glfwSetWindowUserPointer(window, &data);
		glfwSetCursorPos(window, 0.f, 0.f);
		initOpenCL(data);
		initInteropAndKernel(data);

		while (!glfwWindowShouldClose(window))
			renderParticles(window, data);
		cleanupCLobjects(data);

		glfwDestroyWindow(window);
		glfwTerminate();
	}
	catch(const std::exception& e)
	{
		std::cerr << "Exception: " << e.what() << '\n';
	}
	
	return 0;
}