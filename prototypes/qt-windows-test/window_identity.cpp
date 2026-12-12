#include "window_identity.h"

#include <windows.h>
#include <propsys.h>
#include <propkey.h>
#include <propvarutil.h>
#include <shellapi.h>
#include <shobjidl.h>

namespace {
QString hresultText(const char *step, HRESULT result)
{
	return QStringLiteral("%1 0x%2").arg(QLatin1String(step)).arg(quint32(result), 8, 16, QLatin1Char('0'));
}

IPropertyStore *storeFor(QWindow *window, HRESULT *result)
{
	IPropertyStore *store = nullptr;
	*result = SHGetPropertyStoreForWindow(reinterpret_cast<HWND>(window->winId()), IID_PPV_ARGS(&store));
	return SUCCEEDED(*result) ? store : nullptr;
}
}

QString setWindowAppId(QWindow *window, const QString &appId)
{
	HRESULT result = S_OK;
	IPropertyStore *store = storeFor(window, &result);
	if (!store)
		return hresultText("SHGetPropertyStoreForWindow", result);
	PROPVARIANT value;
	result = InitPropVariantFromString(reinterpret_cast<PCWSTR>(appId.utf16()), &value);
	if (SUCCEEDED(result)) {
		result = store->SetValue(PKEY_AppUserModel_ID, value);
		PropVariantClear(&value);
	}
	if (SUCCEEDED(result))
		result = store->Commit();
	store->Release();
	return SUCCEEDED(result) ? QString() : hresultText("SetValue", result);
}

QString windowAppId(QWindow *window)
{
	HRESULT result = S_OK;
	IPropertyStore *store = storeFor(window, &result);
	if (!store)
		return {};
	PROPVARIANT value;
	PropVariantInit(&value);
	QString appId;
	if (SUCCEEDED(store->GetValue(PKEY_AppUserModel_ID, &value)) && value.vt == VT_LPWSTR)
		appId = QString::fromWCharArray(value.pwszVal);
	PropVariantClear(&value);
	store->Release();
	return appId;
}
