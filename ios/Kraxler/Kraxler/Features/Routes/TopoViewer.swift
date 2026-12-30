import SwiftUI

final class TopoViewer: UIViewController, UIScrollViewDelegate {
    private let gallery: TopoGallery
    private let pager = UIScrollView()
    private let shade = UIView()
    private lazy var pull: UIPanGestureRecognizer = {
        let recognizer = UIPanGestureRecognizer(target: self, action: #selector(dragPhoto))
        recognizer.maximumNumberOfTouches = 1
        recognizer.delegate = self
        return recognizer
    }()
    private var pages: [TopoScrollView] = []
    private(set) var currentIndex: Int
    var onClose: (() -> Void)?
    private lazy var header = UIHostingController(rootView: headerContent)

    private var headerContent: TopoViewerHeader {
        TopoViewerHeader(number: gallery.photos[currentIndex].topo.numberCaption) { [weak self] in
            self?.dismiss(animated: true)
        }
    }

    init(gallery: TopoGallery, initialIndex: Int) {
        self.gallery = gallery
        currentIndex = initialIndex
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalPresentationCapturesStatusBarAppearance = true
        overrideUserInterfaceStyle = .dark
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    var zoomOptions: UIViewController.Transition.ZoomOptions {
        let options = UIViewController.Transition.ZoomOptions()
        options.dimmingColor = .clear
        options.interactiveDismissShouldBegin = { _ in false }
        options.alignmentRectProvider = { [weak self] _ in
            guard let self else { return nil }
            self.view.layoutIfNeeded()
            let page = self.pages[self.currentIndex]
            return page.photoRect(in: self.view)
        }
        return options
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.addGestureRecognizer(pull)
        pager.isPagingEnabled = true
        pager.isScrollEnabled = gallery.photos.count > 1
        pager.showsHorizontalScrollIndicator = false
        pager.contentInsetAdjustmentBehavior = .never
        pager.delegate = self
        view.addSubview(pager)
        for (index, photo) in gallery.photos.enumerated() {
            let page = TopoScrollView(description: photo.topo.imageDescription)
            page.onZoom = { [weak self] fitted in
                guard let self, self.currentIndex == index else { return }
                self.pager.isScrollEnabled = fitted && self.pages.count > 1
            }
            pager.addSubview(page)
            pages.append(page)
        }

        addChild(header)
        header.view.backgroundColor = .clear
        view.addSubview(header.view)
        header.didMove(toParent: self)
        showPage(currentIndex)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // The presentation container stays still while iOS zooms the image.
        guard let surface = presentationController?.containerView else { return }
        shade.frame = surface.bounds
        shade.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        shade.isUserInteractionEnabled = false
        shade.backgroundColor = .black
        shade.alpha = 0
        surface.insertSubview(shade, at: 0)
        if let coordinator = transitionCoordinator {
            coordinator.animate(alongsideTransition: { _ in self.shade.alpha = 1 })
        } else {
            shade.alpha = 1
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        transitionCoordinator?.animate(alongsideTransition: { _ in self.shade.alpha = 0 })
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        shade.removeFromSuperview()
        if isBeingDismissed { onClose?() }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        gallery.select(currentIndex)
    }

    override func updateProperties() {
        super.updateProperties()
        for (index, page) in pages.enumerated() {
            page.display(gallery.images[index], failed: gallery.failures.contains(index))
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.safeAreaLayoutGuide.layoutFrame
        let headerHeight = max(KraxlerDesign.controlSize, header.sizeThatFits(in: safe.size).height)
        let (bar, bounds) = safe.divided(atDistance: headerHeight, from: .minYEdge)
        header.view.frame = bar
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        guard pager.bounds.size != bounds.size || pager.center != center else { return }
        pager.bounds.size = bounds.size
        pager.center = center
        pager.contentSize = CGSize(width: bounds.width * CGFloat(pages.count), height: bounds.height)
        for (index, page) in pages.enumerated() {
            page.frame = CGRect(origin: CGPoint(x: CGFloat(index) * bounds.width, y: 0), size: bounds.size)
        }
        pager.contentOffset.x = CGFloat(currentIndex) * bounds.width
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { settlePage() }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { settlePage() }
    }

    private func settlePage() {
        guard pager.bounds.width > 0 else { return }
        let index = Int((pager.contentOffset.x / pager.bounds.width).rounded())
        guard pages.indices.contains(index) else { return }
        showPage(index)
        gallery.select(index)
    }

    private func showPage(_ selected: Int) {
        if currentIndex != selected {
            currentIndex = selected
            header.rootView = headerContent
        }
        for (index, page) in pages.enumerated() {
            page.accessibilityElementsHidden = index != selected
        }
    }

    override func accessibilityPerformEscape() -> Bool {
        dismiss(animated: true)
        return true
    }
}

extension TopoViewer: UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        let velocity = pull.velocity(in: view)
        return pages[currentIndex].isFitted && !pager.isDecelerating && !pager.isDragging
            && velocity.y > abs(velocity.x)
    }

    @objc private func dragPhoto() {
        let translation = pull.translation(in: view)
        let dy = max(0, translation.y)
        let height = max(1, view.bounds.height)
        switch pull.state {
        case .began, .changed:
            let progress = min(1, dy / (height * 0.4))
            shade.alpha = 1 - progress
            header.view.alpha = max(0, 1 - 4 * progress)
            if !UIAccessibility.isReduceMotionEnabled {
                let scale = 1 - 0.28 * progress
                pager.transform = CGAffineTransform(translationX: translation.x, y: dy)
                    .scaledBy(x: scale, y: scale)
            }
        case .ended:
            let speed = pull.velocity(in: view).y
            if dy > 24 && dy + speed * 0.16 > height * 0.16 {
                dismiss(animated: true)
            } else {
                restorePhoto()
            }
        case .cancelled, .failed:
            restorePhoto()
        default:
            break
        }
    }

    private func restorePhoto() {
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0.15 : 0.28,
                       delay: 0, options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]) {
            self.pager.transform = .identity
            self.shade.alpha = 1
            self.header.view.alpha = 1
        }
    }
}

private struct TopoViewerHeader: View {
    let number: String?
    let close: () -> Void

    var body: some View {
        HStack {
            if let number {
                Text("Route number \(number)").font(.headline)
            }
            Spacer()
            CardCloseButton(identifier: "topo-viewer-close", label: "Close topo", action: close)
        }
        .padding(.horizontal, KraxlerDesign.pagePadding)
        .preferredColorScheme(.dark)
    }
}
