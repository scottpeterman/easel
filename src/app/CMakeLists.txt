qt_add_executable(easeletch WIN32 MACOSX_BUNDLE
    main.cpp
)

qt_add_resources(easeletch "icons"
    PREFIX "/icons"
    BASE icons
    FILES icons/easeletch.png
)

target_link_libraries(easeletch PRIVATE easeletch_ui)

set_target_properties(easeletch PROPERTIES
    MACOSX_BUNDLE_BUNDLE_NAME "Easeletch"
    MACOSX_BUNDLE_GUI_IDENTIFIER "io.github.scottpeterman.easeletch"
    MACOSX_BUNDLE_BUNDLE_VERSION "${PROJECT_VERSION}"
    MACOSX_BUNDLE_SHORT_VERSION_STRING "${PROJECT_VERSION}"
)
if(APPLE)
    set_target_properties(easeletch PROPERTIES OUTPUT_NAME "Easeletch")
endif()

if(ANDROID)
    # versionCode must rise with every release: 0.15.4 -> 1504.
    math(EXPR EASELETCH_VERSION_CODE
        "${PROJECT_VERSION_MAJOR} * 10000 + ${PROJECT_VERSION_MINOR} * 100 + ${PROJECT_VERSION_PATCH}")
    set_target_properties(easeletch PROPERTIES
        QT_ANDROID_PACKAGE_NAME "io.github.scottpeterman.easeletch"
        QT_ANDROID_APP_NAME "Easeletch"
        QT_ANDROID_VERSION_NAME "${PROJECT_VERSION}"
        QT_ANDROID_VERSION_CODE "${EASELETCH_VERSION_CODE}"
        QT_ANDROID_PACKAGE_SOURCE_DIR "${PROJECT_SOURCE_DIR}/packaging/android"
        QT_ANDROID_APP_ICON "@mipmap/ic_launcher"
    )
else()
    install(TARGETS easeletch
        BUNDLE DESTINATION .
        RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
    )
endif()

if(WIN32 OR APPLE)
    # windeployqt / macdeployqt run at install time. Requires Qt 6.5+.
    qt_generate_deploy_app_script(
        TARGET easeletch
        OUTPUT_SCRIPT easeletch_deploy_script
        NO_UNSUPPORTED_PLATFORM_ERROR
    )
    install(SCRIPT ${easeletch_deploy_script})
endif()

if(WIN32)
    # Ship the MSVC runtime so users don't need the VC++ redistributable.
    set(CMAKE_INSTALL_SYSTEM_RUNTIME_DESTINATION ${CMAKE_INSTALL_BINDIR})
    include(InstallRequiredSystemLibraries)
endif()

if(UNIX AND NOT APPLE AND NOT ANDROID)
    install(FILES ${PROJECT_SOURCE_DIR}/packaging/linux/easeletch.desktop
        DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
    install(FILES icons/easeletch.png
        DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/256x256/apps)
endif()
