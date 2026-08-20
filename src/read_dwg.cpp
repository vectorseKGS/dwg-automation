#include "OdaCommon.h"
#include "DbDatabase.h"
#include "ExSystemServices.h"
#include "ExHostAppServices.h"
#include "StaticRxObject.h"

#define STL_USING_IOSTREAM
#include "OdaSTL.h"

class MyServices : public ExSystemServices, public ExHostAppServices
{
protected:
    ODRX_USING_HEAP_OPERATORS(ExSystemServices);
};

namespace {

const wchar_t* dwgVersionName(OdDb::DwgVersion version)
{
    switch (version) {
        case OdDb::vAC15:  return L"AutoCAD 2000 (R15)";
        case OdDb::vAC18:  return L"AutoCAD 2004 (R18)";
        case OdDb::vAC21:  return L"AutoCAD 2007 (R21)";
        case OdDb::vAC24:  return L"AutoCAD 2010 (R24)";
        case OdDb::vAC27:  return L"AutoCAD 2013 (R27)";
        case OdDb::vAC32:  return L"AutoCAD 2018 (R32)";
        default:           return L"Unknown";
    }
}

}

int main(int argc, char* argv[])
{
    if (argc != 2) {
        odPrintConsoleString(L"Usage: read_dwg <path-to-dwg>\n");
        return 1;
    }

    int result = 0;

    OdStaticRxObject<MyServices> svcs;
    odInitialize(&svcs);

    try {
        OdString path(argv[1]);
        OdDbDatabasePtr pDb = svcs.readFile(path.c_str());

        OdDb::DwgVersion version = pDb->originalFileVersion();
        odPrintConsoleString(L"Original filename: %ls\n", pDb->getFilename().c_str());
        odPrintConsoleString(L"Version: %ls (%d)\n", dwgVersionName(version), static_cast<int>(version));
    }
    catch (OdError& e) {
        odPrintConsoleString(L"ODA Error: %ls\n", e.description().c_str());
        result = 1;
    }

    odUninitialize();
    return result;
}
