# Static libraries expose their private link dependencies, so make those targets known up front
if(NOT WASM_PREFIND_DONE)
  set(WASM_PREFIND_DONE TRUE)
  foreach(pkg IN LISTS WASM_PREFIND)
    find_package(${pkg} REQUIRED CONFIG)
  endforeach()
endif()
