# Where to find bundles
To work on XR projects you need the XR Studio environment installed on the system.
XR Studio is typically installed under the absolute path `C:\AVEVA\XR\Bundle`. This is a conventional installation root, not a relative project path; it can instead be installed under another drive or user-selected directory.
The XR Bundle root may contain multiple complete installations of the XR environment.
Versioning follows Semantic Versioning; the 4th digit is the build number.
When launching or validating an existing project, first use the exact version in the project's child `<Framework currentVersion="...">` element. If that version is not installed, identify the latest available versioned Runtime and its absolute `XRViewer.exe` path, and report to the user that the manifest Framework version is unavailable. Do not silently substitute a different Runtime without the user's explicit approval; how to proceed from there (prompting, skipping, or another course of action) is the consuming agent's own policy, not a rule of this reference.

AVEVA/XR/BUNDLE/
├── Package
|   ├── Core_x.x.x.x         # contains all the packages, templates etc to generate data for XR projects (generic version)
|   └── Core_5.1.0.7059198   # contains all the packages, templates etc to generate data for XR projects (this is for 5.1.0 version)
└── Runtime
    ├── XR_x.x.x.x           # contains all the executables including XR Studio, xrviewer, all the tools etc (generic version)
    └── XR_5.1.0.7059198     # contains all the executables including XR Studio, xrviewer, all the tools etc (this is for 5.1.0 version)

The main executable to launch XR projects is `XRViewer.exe`, located at `<XR Bundle root>\Runtime\XR_<Framework.currentVersion>\Apps\xrviewer\XRViewer.exe`.
For example, a project with `<Framework currentVersion="5.1.0.7059198">` uses `C:\AVEVA\XR\Bundle\Runtime\XR_5.1.0.7059198\Apps\xrviewer\XRViewer.exe` when that conventional root is installed.


# Structure and content of a Core bundle (found inside the AVEVA/XR/BUNDLE/Package)
A Core bundle contains Templates, ItemTemplates, Scripts etc to be used when creating projects.
The structure is this:

Core_x.x.x.x/
├── BuildScripts/           # Contains Scripts used by XR Studio to do several tasks
├── CfgFiles/               # Contains templates for configuration files
├── ItemTemplates/              # Contains ItemTemplates, divided in categories and directories, each item_template.xml file describe a template and the operations to create it
├── ModulePaks/                 # Contains pak files for modules, each one with his own .xml file descriptor
├── Plugins/                    # Contains plugins to be used by the plugin node
└── bundle_manifest.xml         # Contains a definition of everything that is contained inside the Bundle


# Structure and content of a XR bundle (found inside the AVEVA/XR/BUNDLE/Runtime)
A XR bundle contains Apps, Data used by a release, tools and all the things needed to launch XRStudio and all the other applications
The structure is this:

XR_x.x.x.x/
├── Apps/                 # Contains The Runtime environments useful to launch xrviewer, xrviewernx, xrbridge etc
├── BuildScripts/         # Contains Scripts used by XR Studio to do several tasks
├── CfgFiles/             # Contains templates for configuration files
├── Data/                 # Contains common data to be used by several tools
├── Docs/                 # Contains links that point to the online documentation
├── IDE/                  # Contains XR Studio executable and all dependencies dll
├── Make/                 # Contains the XR Studio dedicated Make tool called `Maker.exe` and other useful tools to distribute XR projects
├── Pak/                  # Contains modules directly used by XR Studio to provide capabilities
├── Tools/                # Contains generic tools
└── bundle_manifest.xml   # Contains a definition of everything that is contained inside the Bundle

# Important paths
Given an absolute XR Bundle root, `XRViewer.exe` is at `<XR Bundle root>\Runtime\XR_<Framework.currentVersion>\Apps\xrviewer\XRViewer.exe`.
Shaders are inside `<XR Bundle root>\Runtime\XR_<Framework.currentVersion>\Data\_common\GameData\Shaders\user`.

