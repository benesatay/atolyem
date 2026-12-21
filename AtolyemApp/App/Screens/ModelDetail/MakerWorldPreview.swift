import SwiftUI
import WebKit
import AtolyemKit

@MainActor final class MakerWorldPageState:ObservableObject {
    @Published var loading=true
    @Published var failure:String?
    @Published var reload=0
}

/// Ordinary isolated web content. No script bridge, archive access or printer credentials.
/// Sign-in never happens here: `onSignInNeeded` hands the model page to the default browser.
struct MakerWorldPreview:NSViewRepresentable {
    let url:URL
    @ObservedObject var state:MakerWorldPageState
    /// Sayfanın "Open in Bambu Studio" düğmesi doğrulanmış Studio bağlantısıyla çağrılır; açmak view model'in işidir.
    var onOpenInStudio:(URL)->Void={_ in}
    /// MakerWorld giriş istediğinde o an açık olan model sayfasıyla çağrılır.
    var onSignInNeeded:(_ page:URL?)->Void={_ in}
    func makeCoordinator()->Coordinator {Coordinator(state)}
    func makeNSView(context:Context)->WKWebView {
        let config=WKWebViewConfiguration()
        // Keep website consent across model windows and app restarts.
        // WebKit storage belongs to Atölyem, separate from the default browser.
        config.websiteDataStore = .default()
        config.preferences.javaScriptCanOpenWindowsAutomatically=false
        config.mediaTypesRequiringUserActionForPlayback = .all
        config.allowsAirPlayForMediaPlayback=false
        let web=WKWebView(frame:.zero,configuration:config)
        web.navigationDelegate=context.coordinator;web.uiDelegate=context.coordinator
        web.allowsBackForwardNavigationGestures=true
        context.coordinator.url=url;context.coordinator.reload=state.reload
        context.coordinator.onOpenInStudio=onOpenInStudio;context.coordinator.onSignInNeeded=onSignInNeeded
        web.load(URLRequest(url:url))
        return web
    }
    func updateNSView(_ web:WKWebView,context:Context) {
        if context.coordinator.url != url || context.coordinator.reload != state.reload {
            context.coordinator.url=url;context.coordinator.reload=state.reload
            web.load(URLRequest(url:url,cachePolicy:.reloadRevalidatingCacheData))
        }
    }
    final class Coordinator:NSObject,WKNavigationDelegate,WKUIDelegate {
        let state:MakerWorldPageState
        var url:URL?;var reload=0
        var onOpenInStudio:(URL)->Void={_ in}
        var onSignInNeeded:(_ page:URL?)->Void={_ in}
        init(_ state:MakerWorldPageState){self.state=state}
        func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void) {
            guard let u=action.request.url else{decisionHandler(.cancel);return}
            if u.scheme?.lowercased()=="bambustudioopen" {
                // MakerWorld'ün "Open in Bambu Studio" düğmesi: model Studio'da indirilip açılır.
                if let open=ExternalLinks.studioOpenRequest(u) {
                    onOpenInStudio(open)
                } else {
                    state.failure="Bu bağlantı Bambu Studio’nun güvendiği bir MakerWorld indirmesi değil; açılmadı."
                }
                decisionHandler(.cancel);return
            }
            if action.targetFrame?.isMainFrame != false, ExternalLinks.isSignInPage(u) {
                onSignInNeeded(webView.url.flatMap{ExternalLinks.isMakerWorldPage($0) ? $0 : nil} ?? url)
                decisionHandler(.cancel);return
            }
            if action.targetFrame?.isMainFrame != false {
                guard ExternalLinks.isMakerWorldPage(u) else {
                    state.loading=false;state.failure="Bu bağlantı MakerWorld dışına gidiyor. Gerekirse kaynak sayfayı varsayılan tarayıcıda aç."
                    decisionHandler(.cancel);return
                }
                if action.targetFrame==nil{webView.load(action.request);decisionHandler(.cancel);return}
            }
            decisionHandler(.allow)
        }
        func webView(_ webView:WKWebView,didStartProvisionalNavigation navigation:WKNavigation!){state.loading=true;state.failure=nil}
        func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){state.loading=false}
        func webView(_ webView:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error){failed(error)}
        func webView(_ webView:WKWebView,didFail navigation:WKNavigation!,withError error:Error){failed(error)}
        func failed(_ error:Error) {
            if (error as NSError).code==NSURLErrorCancelled{return}
            state.loading=false;state.failure="MakerWorld önizlemesi yüklenemedi. Yenileyebilir veya doğrudan varsayılan tarayıcıda açabilirsin."
        }
        func webView(_ webView:WKWebView,requestMediaCapturePermissionFor origin:WKSecurityOrigin,initiatedByFrame frame:WKFrameInfo,type:WKMediaCaptureType,decisionHandler:@escaping(WKPermissionDecision)->Void){decisionHandler(.deny)}
    }
}
