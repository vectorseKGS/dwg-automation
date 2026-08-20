# Locates the ODA (Open Design Alliance) Kernel/Drawings SDK and exposes it
# as the ODA::SDK interface target. The SDK is licensed software, downloaded
# from your ODA account portal and extracted somewhere on disk -- it is never
# fetched or vendored by this build.
#
# Point CMake at your extracted kit with either:
#   -DODA_SDK_ROOT=/path/to/kit
# or the ODA_SDK_ROOT environment variable.
#
# Kit layout (confirmed against the 2027.7 Kernel + Drawings Linux x64/GCC13
# dynamic kit -- headers are split per module rather than one Inc/ folder):
#   <ODA_SDK_ROOT>/Kernel/Include/      core headers (OdaCommon.h, ...)
#   <ODA_SDK_ROOT>/KernelBase/Include/  low-level alloc/platform headers
#   <ODA_SDK_ROOT>/Drawing/Include/     DWG headers (DbDatabase.h, ...)
#   <ODA_SDK_ROOT>/bin/<abi>/           linkable .so libraries + runtime
#                                       .tx format modules, e.g. bin/lnxX64_13dll/
#   <ODA_SDK_ROOT>/lib/<abi>/           static third-party .a libraries
#
# ODA_SDK_MODULES lists which per-module Include dirs to add (defaults to
# Kernel;KernelBase;Drawing); extend it once more components are merged in
# (Dgn, Exchange, ...). Modules not present under ODA_SDK_ROOT are skipped.
#
# ODA_SDK_LIBRARIES chooses which libraries from bin/<abi>/ and lib/<abi>/
# get linked. Defaults to the minimal set for DWG read/write (TD_Db TD_DbCore
# TD_Ge TD_Root TD_DbRoot TD_Alloc TD_Key) -- override it before
# include(FindODA) if you need more. TD_Key (a static lib under lib/<abi>/)
# provides OdDbHostAppServices2::key(), which ExHostAppServices requires --
# without it you get "undefined reference to vtable for OdDbHostAppServices2"
# at link time.

if(NOT ODA_SDK_ROOT)
    if(DEFINED ENV{ODA_SDK_ROOT})
        set(ODA_SDK_ROOT "$ENV{ODA_SDK_ROOT}" CACHE PATH "Root of the extracted ODA SDK kit")
    endif()
endif()

if(NOT ODA_SDK_MODULES)
    set(ODA_SDK_MODULES Kernel KernelBase Drawing)
endif()

if(NOT DEFINED ODA_SDK_LIBRARIES)
    set(ODA_SDK_LIBRARIES TD_Db TD_DbCore TD_Ge TD_Root TD_DbRoot TD_Alloc TD_Key)
endif()

set(ODA_SDK_FOUND FALSE)

if(ODA_SDK_ROOT)
    if(NOT ODA_SDK_ABI_DIR)
        file(GLOB _oda_bin_candidates LIST_DIRECTORIES true "${ODA_SDK_ROOT}/bin/*")
        if(_oda_bin_candidates)
            list(GET _oda_bin_candidates 0 _oda_bin_dir)
            get_filename_component(ODA_SDK_ABI_DIR "${_oda_bin_dir}" NAME)
        endif()
    endif()

    set(ODA_SDK_BIN_DIR "${ODA_SDK_ROOT}/bin/${ODA_SDK_ABI_DIR}")
    set(ODA_SDK_LIB_DIR "${ODA_SDK_ROOT}/lib/${ODA_SDK_ABI_DIR}")

    set(ODA_SDK_INCLUDE_DIRS "")
    foreach(_oda_module IN LISTS ODA_SDK_MODULES)
        set(_oda_module_inc "${ODA_SDK_ROOT}/${_oda_module}/Include")
        if(EXISTS "${_oda_module_inc}")
            list(APPEND ODA_SDK_INCLUDE_DIRS "${_oda_module_inc}")
        endif()
    endforeach()

    if(ODA_SDK_INCLUDE_DIRS AND EXISTS "${ODA_SDK_BIN_DIR}")
        set(ODA_SDK_FOUND TRUE)

        add_library(ODA::SDK INTERFACE IMPORTED)
        target_include_directories(ODA::SDK INTERFACE ${ODA_SDK_INCLUDE_DIRS})
        # ODA's .so files reference each other (e.g. TD_DbCore needs symbols
        # from TD_Ge), but the linker's --as-needed default (Debian/Ubuntu)
        # only keeps a library if something already-processed directly needs
        # it, which this dependency graph doesn't satisfy in a single pass.
        # --no-as-needed forces every explicitly listed ODA library to get a
        # real DT_NEEDED entry, matching how ODA's own build links its libs.
        target_link_options(ODA::SDK INTERFACE "-Wl,--no-as-needed")
        target_link_directories(ODA::SDK INTERFACE "${ODA_SDK_BIN_DIR}")
        if(EXISTS "${ODA_SDK_LIB_DIR}")
            target_link_directories(ODA::SDK INTERFACE "${ODA_SDK_LIB_DIR}")
        endif()
        if(ODA_SDK_LIBRARIES)
            target_link_libraries(ODA::SDK INTERFACE ${ODA_SDK_LIBRARIES})
        endif()

        # Matches how ODA's own build configures a dynamic (dll) kit: it
        # switches OD_TOOLKIT_EXPORT/IMPORT to real visibility attributes and
        # skips the static-module-map registration path in app code.
        target_compile_definitions(ODA::SDK INTERFACE _TOOLKIT_IN_DLL_)

        # Local/dev convenience: bake an absolute rpath so the built binary
        # finds the ODA .so files without manually exporting LD_LIBRARY_PATH.
        # Containers should NOT rely on this -- the host path won't exist
        # there, so the runtime image needs its own copy of these libs with
        # a container-relative rpath (e.g. $ORIGIN) instead.
        target_link_options(ODA::SDK INTERFACE "-Wl,-rpath,${ODA_SDK_BIN_DIR}")

        message(STATUS "ODA SDK found: modules=${ODA_SDK_INCLUDE_DIRS} bin=${ODA_SDK_BIN_DIR}")

        # ExSystemServices/ExHostAppServices are ODA's example glue classes
        # that every app needs (host/system services callbacks) -- shipped
        # as source under Extensions/ExServices, not prebuilt into the .so.
        set(_oda_ex_kernel_dir "${ODA_SDK_ROOT}/Kernel/Extensions/ExServices")
        set(_oda_ex_drawing_dir "${ODA_SDK_ROOT}/Drawing/Extensions/ExServices")
        if(EXISTS "${_oda_ex_kernel_dir}" AND EXISTS "${_oda_ex_drawing_dir}")
            add_library(oda_ex_services STATIC
                "${_oda_ex_kernel_dir}/ExSystemServices.cpp"
                "${_oda_ex_kernel_dir}/ExPrintConsole.cpp"
                "${_oda_ex_kernel_dir}/RxSystemServicesImpl.cpp"
                "${_oda_ex_kernel_dir}/OdFileBuf.cpp"
                "${_oda_ex_drawing_dir}/ExHostAppServices.cpp"
            )
            target_include_directories(oda_ex_services PUBLIC "${_oda_ex_kernel_dir}" "${_oda_ex_drawing_dir}")
            target_link_libraries(oda_ex_services PUBLIC ODA::SDK)
            add_library(ODA::ExServices ALIAS oda_ex_services)

            # ODA's own build convention (see build/oda.cmake's
            # add_activation_include_dirs()): the OdActivationInfo license
            # file lives under ThirdParty/activation and is picked up as a
            # fallback include dir wherever ExSystemServices.h is compiled.
            set(_oda_activation_dir "${ODA_SDK_ROOT}/ThirdParty/activation")
            if(EXISTS "${_oda_activation_dir}/OdActivationInfo")
                target_include_directories(oda_ex_services PUBLIC "${_oda_activation_dir}")
            else()
                message(WARNING "ODA activation file not found at ${_oda_activation_dir}/OdActivationInfo -- targets including ExSystemServices.h will fail to compile")
            endif()
        endif()
    else()
        message(WARNING "ODA_SDK_ROOT is set to '${ODA_SDK_ROOT}' but no module Include/ dirs or bin/<abi>/ were found under it")
    endif()
else()
    message(STATUS "ODA_SDK_ROOT not set -- building without the ODA SDK")
endif()
