#include <precomp.h>

#include "svcwndhold.h"

#include <bfc/common.h>

#include <api/service/svcs/svc_wndcreate.h>

#include <api/wnd/wndclass/blankwnd.h>

ServiceWndHolder::ServiceWndHolder(ifc_window *_child, svc_windowCreate *_svc) :
 child(nullptr), svc(nullptr) 
 {
  setChild(_child, _svc);
}

ServiceWndHolder::~ServiceWndHolder() 
{
  if (svc != nullptr) 
	{
    svc->destroyWindow(child);
    if (!svc->refcount()) 
      WASABI_API_SVC->service_release(svc);
  } else {
    delete static_cast<BaseWnd*>(child);
  }
}

int ServiceWndHolder::setChild(ifc_window *_child, svc_windowCreate *_svc) 
{
  if (child == _child && svc == _svc) return 0;

  if (child != nullptr) {
    if (svc != nullptr) {
      svc->destroyWindow(child);
      if (!svc->refcount()) 
        WASABI_API_SVC->service_release(svc);
      svc = nullptr;
    } else {
      delete static_cast<BaseWnd*>(child);
    }
  child = nullptr;
  } 
  
  child = _child;
  svc = _svc;

  return 1;
}

ifc_window *ServiceWndHolder::rootwndholder_getRootWnd() {
  return child ? child : SERVICEWNDHOLDER_PARENT::rootwndholder_getRootWnd();
}
