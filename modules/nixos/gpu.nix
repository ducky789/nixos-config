{ lib, ... }:
{
  # AMD iGPU + NVIDIA dGPU (PRIME offload)
  hardware.graphics.enable = true;

  # opensubdiv's CUDA build races under parallel make (static and dynamic GPU targets
  # both generate cudaKernel.cu.o). Serialize it only when CUDA is on, so the
  # non-CUDA package keeps its hash and stays cached.
  nixpkgs.overlays = [
    (_final: prev: {
      opensubdiv = prev.opensubdiv.overrideAttrs (
        old:
        lib.optionalAttrs (lib.elem "-DNO_CUDA:BOOL=FALSE" (lib.flatten (old.cmakeFlags or [ ]))) {
          enableParallelBuilding = false;
        }
      );
    })
  ];

  hardware.amdgpu.opencl.enable = true;
  # Load amdgpu early so the console font isn't reset
  hardware.amdgpu.initrd.enable = true;

  services.xserver.videoDrivers = [
    "amdgpu"
    "nvidia"
  ];

  hardware.nvidia = {
    powerManagement.enable = true;
    open = false;
    nvidiaSettings = false;
    prime = {
      offload.enable = true;
      offload.enableOffloadCmd = true;
      amdgpuBusId = "PCI:5:0:0";
      nvidiaBusId = "PCI:1:0:0";
    };
  };

  environment.variables.VK_ICD_FILENAMES = "/run/opengl-driver/share/vulkan/icd.d/radeon_icd.x86_64.json";
}
