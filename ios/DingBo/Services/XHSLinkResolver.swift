import Foundation

/// Resolve only public Xiaohongshu share-link redirects, without login or cookies.
/// Never invent a deep-link scheme or assume a room ID from an arbitrary path.
final class XHSLinkResolver: NSObject, URLSessionTaskDelegate {
    static func resolve(_ url: URL) async -> URL? {
        guard LinkParser.isXiaohongshuURL(url), let host = url.host?.lowercased(),
              host == "xhslink.com" || host.hasSuffix(".xhslink.com") else { return nil }
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 7
        let delegate = XHSLinkResolver()
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        // HEAD does not fetch the page body. If the service doesn't support it, leave the original link intact.
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.scheme = "https"
        guard let secureURL = components?.url else { return nil }
        var request = URLRequest(url: secureURL)
        request.httpMethod = "HEAD"
        guard let (_, response) = try? await session.data(for: request),
              let result = response.url, LinkParser.isXiaohongshuURL(result),
              result.scheme?.lowercased() == "https", result != url else { return nil }
        return result
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        guard let dest = request.url, LinkParser.isXiaohongshuURL(dest),
              dest.scheme?.lowercased() == "https" else { completionHandler(nil); return }
        completionHandler(request)
    }
}
