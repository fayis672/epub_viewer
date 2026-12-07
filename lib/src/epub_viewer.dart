import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../flutter_epub_viewer.dart';
import 'platform/epub_web_view.dart';
import 'server/book_host.dart';
import 'utils.dart';

/// Callback for text selection events with WebView-relative coordinates.
///
/// Provides precise positioning information for implementing custom selection UI.
/// All rectangles are relative to the WebView's coordinate system (not screen coordinates).
///
/// Parameters:
/// * [selectedText] - The text that was selected
/// * [cfiRange] - The EPUB CFI (Canonical Fragment Identifier) range for the selection
/// * [selectionRect] - The bounding rectangle of the selected text (WebView-relative)
/// * [viewRect] - The bounding rectangle of the entire WebView
typedef EpubSelectionCallback =
    void Function(
      String selectedText,
      String cfiRange,
      Rect selectionRect,
      Rect viewRect,
    );

class EpubViewer extends StatefulWidget {
  const EpubViewer({
    super.key,
    required this.epubController,
    required this.epubSource,
    this.initialCfi,
    this.initialXPath,
    this.onChaptersLoaded,
    this.onEpubLoaded,
    this.onLocationLoaded,
    this.onRelocated,
    this.onTextSelected,
    this.displaySettings,
    this.selectionContextMenu,
    this.onAnnotationClicked,
    this.onSelection,
    this.onSelectionChanging,
    this.onDeselection,
    this.onInitialPositionLoading,
    this.onInitialPositionLoaded,
    this.onTouchDown,
    this.onTouchUp,
    this.onFootnoteTapped,
    this.onLoadError,
    this.initialLocations,
    this.onLocationsGenerated,
    this.suppressNativeContextMenu = false,
    this.clearSelectionOnPageChange = true,
    this.selectAnnotationRange = false,
    this.useLocalServer = true,
  });

  //Epub controller to manage epub
  final EpubController epubController;

  ///Epub source, accepts url, file or assets
  ///opf format is not tested, use with caution
  ///
  ///Passing a source that is not equal to the previous one (see
  ///[EpubSource.==]) loads the new book in place.
  final EpubSource epubSource;

  ///Initial cfi string to  specify which part of epub to load initially
  ///if null, the first chapter will be loaded
  final String? initialCfi;

  ///Initial xpath/XPointer string to specify which part of epub to load initially
  ///if null and initialCfi is also null, the first chapter will be loaded
  final String? initialXPath;

  ///Call back when epub is loaded and displayed
  final VoidCallback? onEpubLoaded;

  /// Callback when the location are generated for epub, progress will be only available after this
  final VoidCallback? onLocationLoaded;

  ///Call back when chapters are loaded
  final ValueChanged<List<EpubChapter>>? onChaptersLoaded;

  ///Call back when epub page changes
  final ValueChanged<EpubLocation>? onRelocated;

  ///Callback when initial position loading starts (for showing progress indicator)
  ///Receives the type: 'xpath' or 'cfi'
  final ValueChanged<String>? onInitialPositionLoading;

  ///Callback when initial position loading completes
  final VoidCallback? onInitialPositionLoaded;

  ///Call back when text selection changes
  final ValueChanged<EpubTextSelection>? onTextSelected;

  ///initial display settings
  final EpubDisplaySettings? displaySettings;

  ///Callback for handling annotation click (Highlight and Underline)
  ///Provides the CFI range and the selection rect (same format as onSelection)
  final void Function(String cfiRange, Map<String, dynamic>? rect)?
  onAnnotationClicked;

  /// Context menu for text selection.
  /// If null, the default context menu will be used.
  /// Applies to mobile/desktop only; ignored on the web.
  final EpubContextMenu? selectionContextMenu;

  /// Whether to suppress the native context menu entirely.
  /// When true, no native context menu will be shown on text selection.
  /// Use with [onSelection] to implement custom selection UI.
  final bool suppressNativeContextMenu;

  /// Callback when text is selected with WebView-relative coordinates.
  ///
  /// Fires when:
  /// * User completes initial text selection
  /// * User finishes dragging selection handles (after a 300ms debounce)
  ///
  /// Use this callback to display custom UI at the selection position.
  /// Coordinates are relative to the WebView, not the screen.
  ///
  /// See also:
  /// * [onSelectionChanging] - Called while user is actively dragging handles
  /// * [onDeselection] - Called when selection is cleared
  final EpubSelectionCallback? onSelection;

  /// Callback fired continuously while the user is dragging selection handles.
  ///
  /// This callback helps prevent UI flicker and performance issues by allowing you to
  /// hide custom selection UI while the user is actively adjusting the selection.
  /// Once dragging stops, [onSelection] will be called with the final selection.
  ///
  /// Typical usage:
  /// ```dart
  /// onSelectionChanging: () {
  ///   // Hide custom selection UI while user drags handles
  ///   setState(() => showSelectionMenu = false);
  /// }
  /// ```
  ///
  /// See also:
  /// * [onSelection] - Called when selection is finalized
  final VoidCallback? onSelectionChanging;

  /// Callback when text selection is cleared.
  ///
  /// Fired when the user taps elsewhere or explicitly clears the selection.
  /// Use this to hide any custom selection UI.
  final VoidCallback? onDeselection;

  /// Whether to automatically clear text selection when navigating to a new page.
  ///
  /// When true (default), text selection will be cleared when the user navigates
  /// to a different page using next(), previous(), or toCfi(). This is the standard
  /// behavior in most e-reader applications.
  ///
  /// Set to false if you want to preserve selection across page changes, though
  /// note that the selection may not be visible on the new page.
  final bool clearSelectionOnPageChange;

  /// Whether to programmatically select annotation ranges when clicked.
  ///
  /// When true, clicking on an annotation (highlight/underline) will automatically
  /// select the text range, triggering the selection event with the correct rect.
  /// This is useful for displaying custom selection UI for annotations.
  ///
  /// When false (default), annotation clicks will only trigger [onAnnotationClicked]
  /// without programmatically selecting the text.
  final bool selectAnnotationRange;

  /// Whether to serve the book to the WebView from a local server (Android,
  /// iOS, macOS). Defaults to true.
  ///
  /// The book is then opened like an unpacked folder: only the chapters on
  /// screen and the images they use are read and decoded, instead of passing
  /// the whole file through the JavaScript bridge and unpacking every image
  /// and font before the first page. This opens books faster and uses far
  /// less memory, especially for large or illustrated books.
  ///
  /// The server listens on `127.0.0.1` only, under a random per-book token.
  /// Books it cannot serve (ZIP64, encrypted archives) fall back to the
  /// in-memory path automatically. Ignored on the web.
  final bool useLocalServer;

  /// Callback fired when the user touches down on the EPUB viewer.
  ///
  /// Provides normalized coordinates (0.0-1.0) relative to the WebView dimensions.
  /// Coordinates use the same calculation logic as selection coordinates.
  ///
  /// Fires regardless of whether there's an active text selection, allowing you to:
  /// * Determine which zone of the EPUB viewer was tapped
  /// * Compare tap location with selection location to trigger selection-specific pop-ups
  /// * Control navigation and menus based on tap position
  ///
  /// Parameters:
  /// * [x] - Normalized X coordinate (0.0 = left edge, 1.0 = right edge)
  /// * [y] - Normalized Y coordinate (0.0 = top edge, 1.0 = bottom edge)
  final void Function(double x, double y)? onTouchDown;

  /// Callback fired when the user releases a touch on the EPUB viewer.
  ///
  /// Provides normalized coordinates (0.0-1.0) relative to the WebView dimensions.
  /// Coordinates use the same calculation logic as selection coordinates.
  ///
  /// Fires regardless of whether there's an active text selection, allowing you to:
  /// * Determine which zone of the EPUB viewer was tapped
  /// * Compare tap location with selection location to trigger selection-specific pop-ups
  /// * Control navigation and menus based on tap position
  ///
  /// Parameters:
  /// * [x] - Normalized X coordinate (0.0 = left edge, 1.0 = right edge)
  /// * [y] - Normalized Y coordinate (0.0 = top edge, 1.0 = bottom edge)
  final void Function(double x, double y)? onTouchUp;

  /// Callback fired when the user taps a footnote reference.
  ///
  /// When set, footnote taps no longer navigate to the note; the note's text
  /// is passed here instead, e.g. to show it in a bottom sheet. Use
  /// `epubController.display(cfi: footnote.href)` to navigate to it anyway.
  /// When null (default), footnote links navigate as before.
  ///
  /// A link counts as a footnote reference when the book marks it with
  /// `epub:type="noteref"` or `role="doc-noteref"`, or, for books without
  /// those semantics, when it is a superscript link to a fragment.
  final ValueChanged<EpubFootnote>? onFootnoteTapped;

  /// Callback fired when the book cannot be opened, with an
  /// [EpubLoadException]: the source failed to load (missing file or asset,
  /// HTTP error, no network) or the file is not a valid EPUB.
  ///
  /// When null, the error is reported through [FlutterError.reportError].
  final ValueChanged<EpubLoadException>? onLoadError;

  /// Locations saved from an earlier [onLocationsGenerated] call for this book.
  ///
  /// Locations power `progress` and `toProgressPercentage`; generating them
  /// parses every chapter, which is slow on large books. Passing the cached
  /// value skips that work, so progress is available right away. Store it per
  /// book (and per book version): locations from another book give wrong
  /// progress. An empty or unreadable value falls back to generating.
  final String? initialLocations;

  /// Callback fired with the book's locations, serialized, after they have
  /// been generated. Save the value and pass it back as [initialLocations]
  /// the next time this book is opened. Not called when [initialLocations]
  /// was used.
  final ValueChanged<String>? onLocationsGenerated;

  @override
  State<EpubViewer> createState() => _EpubViewerState();
}

class _EpubViewerState extends State<EpubViewer> {
  Timer?
  _selectionCheckTimer; // Timer to periodically verify selection still exists

  EpubWebViewController? webViewController;

  /// Whether the JS side has signalled `readyToLoad`; before that, a source
  /// change needs no reload (the first load picks up the current source).
  bool _readyToLoad = false;

  /// Incremented per [loadBook] call so a slow, superseded load is dropped.
  int _loadGeneration = 0;

  /// The book currently served to the WebView by URL, if any.
  HostedBook? _hostedBook;

  @override
  void didUpdateWidget(covariant EpubViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_readyToLoad && widget.epubSource != oldWidget.epubSource) {
      loadBook();
    }
  }

  void _reportLoadError(EpubLoadException error) {
    if (widget.onLoadError != null) {
      widget.onLoadError!(error);
      return;
    }
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        library: 'flutter_epub_viewer',
        context: ErrorDescription('while loading an EPUB'),
      ),
    );
  }

  /// Block or unblock gestures using CSS touch-action when selection is active
  void _blockGesturesWhenSelected(bool block) {
    if (!mounted || webViewController == null) return;

    // Use CSS touch-action to block horizontal panning/swiping when selection exists
    // This works at the browser level, before JavaScript event handlers
    unawaited(
      webViewController!
          .callMethod('blockGesturesWhenSelected', [block])
          .catchError((_) {}),
    );
  }

  void _handleSelection({
    required Map<String, dynamic>? rect,
    required String selectedText,
    required String cfi,
  }) {
    if (!mounted) return;

    try {
      final renderBox = context.findRenderObject() as RenderBox;
      final webViewSize = renderBox.size;

      if (rect == null) {
        // Still call onTextSelected for basic selection functionality
        widget.onTextSelected?.call(
          EpubTextSelection(selectedText: selectedText, selectionCfi: cfi),
        );
        return;
      }

      // Convert relative coordinates (0-1) to actual WebView coordinates
      final left = (rect['left'] as num).toDouble();
      final top = (rect['top'] as num).toDouble();
      final width = (rect['width'] as num).toDouble();
      final height = (rect['height'] as num).toDouble();

      final scaledRect = Rect.fromLTWH(
        left * webViewSize.width,
        top * webViewSize.height,
        width * webViewSize.width,
        height * webViewSize.height,
      );

      // Create viewRect in WebView-relative coordinates
      final viewRect = Rect.fromLTWH(
        0,
        0,
        webViewSize.width,
        webViewSize.height,
      );

      // Provide WebView-relative coordinates (not screen coordinates)
      widget.onSelection?.call(
        selectedText,
        cfi,
        scaledRect, // WebView-relative coordinates
        viewRect,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint("Error in _handleSelection: $e");
      }
    }
  }

  void addJavaScriptHandlers() {
    final controller = webViewController;
    if (controller == null) return;

    controller.addHandler("displayed", (data) {
      widget.onEpubLoaded?.call();
    });

    controller.addHandler("chapters", (data) async {
      final chapters = await widget.epubController.parseChapters();
      widget.onChaptersLoaded?.call(chapters);
    });

    controller.addHandler("selection", (data) {
      final cfiString = data[0] as String;
      final selectedText = data[1] as String;
      Map<String, dynamic>? rect;
      String? selectionXpath;

      try {
        if (data.length > 2 && data[2] != null) {
          rect = Map<String, dynamic>.from(data[2] as Map);
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('Error parsing selection rect: $e');
        }
        rect = null;
      }

      try {
        if (data.length > 3 && data[3] != null) {
          selectionXpath = data[3] as String?;
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('Error parsing selection xpath: $e');
        }
        selectionXpath = null;
      }

      // Block gestures when selection is active
      _blockGesturesWhenSelected(true);
      _startSelectionMonitoring();

      // Always call basic text selection callback
      widget.onTextSelected?.call(
        EpubTextSelection(
          selectedText: selectedText,
          selectionCfi: cfiString,
          selectionXpath: selectionXpath,
        ),
      );

      // If we have coordinates and a selection callback, provide full selection info
      if (rect != null && widget.onSelection != null) {
        _handleSelection(rect: rect, selectedText: selectedText, cfi: cfiString);
      }
    });

    // Add deselection handler
    controller.addHandler('selectionCleared', (args) {
      _stopSelectionMonitoring();
      _blockGesturesWhenSelected(false);
      widget.onDeselection?.call();
    });

    // Add selection changing handler (dragging handles)
    controller.addHandler('selectionChanging', (args) {
      widget.onSelectionChanging?.call();
    });

    // Add touch down handler
    controller.addHandler('onTouchDown', (data) {
      try {
        if (data.length >= 2) {
          final x = (data[0] as num).toDouble();
          final y = (data[1] as num).toDouble();
          widget.onTouchDown?.call(x, y);
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('Error parsing onTouchDown coordinates: $e');
        }
      }
    });

    // Add touch up handler
    controller.addHandler('onTouchUp', (data) {
      try {
        if (data.length >= 2) {
          final x = (data[0] as num).toDouble();
          final y = (data[1] as num).toDouble();
          widget.onTouchUp?.call(x, y);
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('Error parsing onTouchUp coordinates: $e');
        }
      }
    });

    controller.addHandler("relocated", (data) {
      var location = data[0];
      widget.onRelocated
          ?.call(EpubLocation.fromJson(Utils.asStringMap(location)));
    });

    controller.addHandler('locationLoaded', (arguments) {
      widget.onLocationLoaded?.call();
    });

    controller.addHandler('initialPositionLoading', (data) {
      String type = 'cfi';
      if (data.isNotEmpty) {
        try {
          if (data[0] is Map) {
            type = (data[0] as Map)['type'] ?? 'cfi';
          } else if (data[0] is String) {
            type = data[0] as String;
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('Error parsing initialPositionLoading type: $e');
          }
        }
      }
      widget.onInitialPositionLoading?.call(type);
    });

    controller.addHandler('initialPositionLoaded', (arguments) {
      widget.onInitialPositionLoaded?.call();
    });

    controller.addHandler("readyToLoad", (data) {
      _readyToLoad = true;
      loadBook();
    });

    controller.addHandler("loadError", (data) {
      final message = data.isNotEmpty ? '${data[0]}' : 'Unknown error';
      _reportLoadError(EpubLoadException('Could not open EPUB: $message'));
    });

    controller.addHandler("locationsGenerated", (data) {
      if (data.isNotEmpty && data[0] is String) {
        widget.onLocationsGenerated?.call(data[0] as String);
      }
    });

    controller.addHandler("markClicked", (data) {
      String cfi = data[0];
      Map<String, dynamic>? rect;
      try {
        if (data.length > 1 && data[1] != null) {
          rect = Map<String, dynamic>.from(data[1] as Map);
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('Error parsing annotation rect: $e');
        }
        rect = null;
      }
      widget.onAnnotationClicked?.call(cfi, rect);
    });

    controller.addHandler("footnoteTapped", (data) {
      try {
        final footnote = EpubFootnote.fromJson(Utils.asStringMap(data[0]));
        widget.onFootnoteTapped?.call(footnote);
      } catch (e) {
        if (kDebugMode) {
          debugPrint('Error parsing footnote: $e');
        }
      }
    });

    // Note: request/response calls (getCurrentLocation, search, extractText,
    // getRectFromCfi, ...) now return their values directly via
    // [EpubWebViewController.callAsync] and no longer need handler channels.
  }

  Future<void> loadBook() async {
    final controller = webViewController;
    if (controller == null) return;

    final generation = ++_loadGeneration;
    // The previous book is replaced (the JS side destroys it in loadBook);
    // stop serving it.
    unawaited(_hostedBook?.close());
    _hostedBook = null;

    String? bookUrl;
    Uint8List? data;
    try {
      if (widget.useLocalServer && isBookHostingSupported) {
        try {
          final hosted = await hostEpub(widget.epubSource);
          if (generation != _loadGeneration || !mounted) {
            unawaited(hosted.close());
            return;
          }
          _hostedBook = hosted;
          bookUrl = hosted.url;
        } on BookHostingUnsupported catch (e) {
          if (kDebugMode) {
            debugPrint('[EpubViewer] Serving by URL not possible ($e); '
                'loading the bytes instead');
          }
        }
      }
      if (bookUrl == null) data = await widget.epubSource.epubData;
    } catch (e) {
      if (generation == _loadGeneration && mounted) {
        _reportLoadError(
          EpubLoadException('Failed to load EPUB source', cause: e),
        );
      }
      return;
    }
    // A newer source was set (or the widget was disposed) while loading.
    if (generation != _loadGeneration || !mounted) return;

    final displaySettings = widget.displaySettings ?? EpubDisplaySettings();
    final String manager = displaySettings.manager.name;
    final String flow = displaySettings.flow.name;
    final String spread = displaySettings.spread.name;
    final bool snap = displaySettings.snap;
    final bool allowScripted = displaySettings.allowScriptedContent;
    final String cfi = widget.initialCfi ?? "";
    final String? initialXPath = widget.initialXPath;
    final String direction =
        widget.displaySettings?.defaultDirection.name ??
        EpubDefaultDirection.ltr.name;
    final int fontSize = displaySettings.fontSize;

    // Custom swipe handling only applies to Android (native snap is used elsewhere).
    final bool useCustomSwipe =
        defaultTargetPlatform == TargetPlatform.android &&
        !displaySettings.useSnapAnimationAndroid;

    final String? foregroundColor = widget
        .displaySettings
        ?.theme
        ?.foregroundColor
        ?.toHex();
    final Map<String, dynamic>? customCss =
        widget.displaySettings?.theme?.customCss;

    final bool clearSelectionOnPageChange = widget.clearSelectionOnPageChange;

    // The iOS/iPad selection-polling fallbacks are only needed on mobile;
    // browsers (and desktop) fire `selectionchange` reliably, so we disable
    // polling there to avoid perpetual background CPU/battery cost.
    final bool usePolling = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);

    controller.callMethod('loadBook', [
      data,
      <String, dynamic>{
        // When set, epub.js opens the book from the local server and `data`
        // is null.
        'url': bookUrl,
        'cfi': cfi,
        'initialXPath': initialXPath,
        'manager': manager,
        'flow': flow,
        'spread': spread,
        'snap': snap,
        'allowScriptedContent': allowScripted,
        'direction': direction,
        'useCustomSwipe': useCustomSwipe,
        'backgroundColor': null,
        'foregroundColor': foregroundColor,
        'fontSize': fontSize,
        'clearSelectionOnPageChange': clearSelectionOnPageChange,
        'selectAnnotationRange': widget.selectAnnotationRange,
        'customCss': customCss,
        'usePolling': usePolling,
        'interceptFootnotes': widget.onFootnoteTapped != null,
        'cachedLocations': widget.initialLocations,
        'reportLocations': widget.onLocationsGenerated != null,
      },
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return createEpubPlatformView(
      EpubPlatformViewConfig(
        backgroundDecoration: widget.displaySettings?.theme?.backgroundDecoration,
        contextMenu: widget.selectionContextMenu,
        suppressNativeContextMenu: widget.suppressNativeContextMenu,
        disableVerticalScroll: widget.displaySettings?.snap ?? false,
        onControllerCreated: (controller) {
          webViewController = controller;
          widget.epubController.setWebViewController(controller);
          addJavaScriptHandlers();
        },
      ),
    );
  }

  /// Start monitoring selection state to ensure blocking persists
  void _startSelectionMonitoring() {
    _stopSelectionMonitoring(); // Stop any existing timer

    _selectionCheckTimer = Timer.periodic(const Duration(milliseconds: 200), (
      timer,
    ) {
      if (!mounted || webViewController == null) {
        timer.cancel();
        return;
      }

      // Check if selection still exists and re-apply blocking if needed
      final checkFuture =
          webViewController?.callMethod('checkSelectionAndReapplyBlocking');
      if (checkFuture != null) {
        unawaited(
          checkFuture.then((result) {
            // If selection no longer exists, stop monitoring
            if (mounted && result == 'no-selection') {
              _stopSelectionMonitoring();
              _blockGesturesWhenSelected(false);
            }
          }).catchError((_) {}),
        );
      }
    });
  }

  /// Stop monitoring selection state
  void _stopSelectionMonitoring() {
    _selectionCheckTimer?.cancel();
    _selectionCheckTimer = null;
  }

  @override
  void dispose() {
    _loadGeneration++;
    unawaited(_hostedBook?.close());
    _hostedBook = null;
    _stopSelectionMonitoring();
    webViewController?.dispose();
    super.dispose();
  }
}
