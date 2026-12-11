// ============================================================================
// Quantum Forge — NGL glue
// ----------------------------------------------------------------------------
// The only JavaScript in the reaction animation. Everything scientific — which
// atoms are bonded, what colour an element gets, which frame is on screen —
// is decided in Dart; this file owns the parts that are specific to NGL's
// version and API, and nothing else.
//
// Every non-obvious call below was established by driving the real library in a
// browser (see tool/ngl_probe.cjs and AVOGADRO_ANIMATION_PARITY.md), because
// several of them are not what the obvious code would be:
//
//   * **XYZ cannot be loaded.** `loadFile(..., {ext:'xyz'})` fails with
//     "autoLoad: ext 'xyz' unknown". It is absent from `ngl@2.5.0` and from the
//     `2.0.0-dev.39` prerelease alike — every format NGL does support appears as
//     a quoted extension in the bundle, and `"xyz"` appears zero times. So the
//     trajectory is handed over as a multi-model **SDF**, which carries both
//     coordinates and connectivity.
//   * **`asTrajectory` alone gives frames, not a player.** Loading an SDF with
//     `{asTrajectory:true}` fills `structure.frames` (atomCount 3, 3 frames for a
//     3-model file) but leaves `comp.trajList` empty: there is no `setFrame` on
//     the structure or the component. `comp.addTrajectory()` is what populates
//     `trajList`, and the entry it adds is what moves the coordinates.
//   * **The frame setter is nested.** `trajList[0].setFrame(n)` works, and so
//     does `trajList[0].trajectory.frame = n` — but `trajList[0].frame` alone
//     does nothing, and `trajList[0].frameCount` is undefined; the count lives on
//     `trajList[0].trajectory.frameCount`.
//   * **A custom colour scheme must be a function, not source text.** Passing a
//     string throws `TypeError: e.call is not a function`. A function whose
//     `atomColor` returns a *numeric* `0xRRGGBB` lands in the geometry buffer
//     byte-exactly — a scheme returning `0x7F7F7F` reads back `#7F7F7F`. An array
//     return does not work (it renders black), and pre-linearising is not needed.
//   * **NGL's `element` scheme is the Jmol table**, measured at `#909090` for
//     carbon. Avogadro's carbon is `#7F7F7F`, so the Avogadro palette needs the
//     custom scheme rather than `colorScheme:'element'`.
//
// Exposed as `window.QuantumForgeNgl`, dependency-free so the probe can exercise
// it directly.
// ============================================================================

(function () {
  'use strict';

  // ── Verification surface ──────────────────────────────────────────────────
  // Read by tool/ngl_probe.cjs, which cannot see into Dart state. `frameSeq`
  // incrementing is proof a trajectory is actually being scrubbed; the atom and
  // bond counts prove the structure reached NGL rather than an empty file.
  var loadSeq = 0;
  var frameSeq = 0;
  var badgeSeq = 0;
  var badgeCallCount = 0;
  var lastStage = null;
  var lastComponent = null;
  var lastLoad = null;
  var lastBadges = null;
  var lastError = null;

  // ── WebGL Stage Pool (< 50 ms INP Navigation) ──────────────────────────
  var _stagePool = [];
  var MAX_POOL_SIZE = 2;

  function _attachContainerObserver(stage, container) {
    if (!stage || !container || typeof ResizeObserver === 'undefined') return;
    try {
      if (stage.__qfContainerObserver) {
        stage.__qfContainerObserver.disconnect();
      }
      var wasZero = (container.clientWidth < 10 || container.clientHeight < 10);
      var observer = new ResizeObserver(function () {
        try {
          var w = container.clientWidth || 0;
          var h = container.clientHeight || 0;
          if (stage.viewer && stage.viewer.container) {
            stage.viewer.container.style.width = '100%';
            stage.viewer.container.style.height = '100%';
          }
          if (typeof stage.handleResize === 'function') {
            stage.handleResize();
          }
          if (w >= 10 && h >= 10 && (wasZero || stage.__qfPendingAutoView)) {
            wasZero = false;
            flushPendingAutoView(stage);
          }
        } catch (_) {}
      });
      observer.observe(container);
      stage.__qfContainerObserver = observer;
    } catch (_) {}
  }

  function acquireStage(container, params) {
    requireNgl();
    // 1. Try to recycle a warm stage from the pool
    while (_stagePool.length > 0) {
      var pooled = _stagePool.pop();
      try {
        if (pooled && pooled.viewer && pooled.viewer.renderer) {
          var gl = pooled.viewer.renderer.getContext();
          if (gl && !gl.isContextLost()) {
            if (container && pooled.viewer.container) {
              pooled.viewer.container.style.display = 'block';
              pooled.viewer.container.style.width = '100%';
              pooled.viewer.container.style.height = '100%';
              container.appendChild(pooled.viewer.container);
            }
            pooled.__qfPendingAutoView = null;
            _attachContainerObserver(pooled, container);
            if (typeof pooled.handleResize === 'function') {
              pooled.handleResize();
            }
            lastStage = pooled;
            return pooled;
          }
        }
      } catch (e) {
        // Discard dead pooled stage
      }
    }

    // 2. Instantiate a fresh stage if pool is empty
    var stage = new window.NGL.Stage(container, params);
    stage.__qfPendingAutoView = null;
    _attachContainerObserver(stage, container);
    lastStage = stage;
    return stage;
  }

  // Pause spinning on tab blur to free GPU/CPU when off-screen
  if (typeof document !== 'undefined') {
    document.addEventListener('visibilitychange', function () {
      if (!lastStage || !lastStage.viewer) return;
      try {
        if (document.hidden && typeof lastStage.setSpin === 'function') {
          lastStage.__qfWasSpinning = !!(lastStage.viewer && lastStage.viewer.spin);
          lastStage.setSpin(false);
        } else if (!document.hidden && lastStage.__qfWasSpinning && typeof lastStage.setSpin === 'function') {
          lastStage.setSpin(true);
        }
      } catch (_) {}
    });
  }

  function releaseStage(stage) {
    if (!stage) return;
    try {
      if (stage.__qfContainerObserver) {
        stage.__qfContainerObserver.disconnect();
        stage.__qfContainerObserver = null;
      }
      if (typeof stage.removeAllComponents === 'function') {
        stage.removeAllComponents();
      }
      if (stage.viewer && typeof stage.viewer.setSpin === 'function') {
        stage.viewer.setSpin(false);
      }
      if (stage.viewer && pooledIsUsable(stage) && _stagePool.length < MAX_POOL_SIZE) {
        if (stage.viewer.container && stage.viewer.container.parentNode) {
          stage.viewer.container.parentNode.removeChild(stage.viewer.container);
        }
        _stagePool.push(stage);
        return;
      }
      if (typeof stage.dispose === 'function') {
        stage.dispose();
      }
    } catch (e) {
      // Ignore cleanup error
    }
  }

  function pooledIsUsable(stage) {
    try {
      if (!stage || !stage.viewer || !stage.viewer.renderer) return false;
      var gl = stage.viewer.renderer.getContext();
      return gl && !gl.isContextLost();
    } catch (_) {
      return false;
    }
  }

  function describe(error) {
    if (error === null || error === undefined) return String(error);
    if (typeof error === 'string') return error;
    var message = (error.name ? error.name + ': ' : '') + (error.message || String(error));
    // Include the first frame of the stack. Several NGL failures surface as a
    // bare TypeError from inside minified code, where the message alone gives no
    // clue which call threw.
    if (error.stack) {
      var frame = String(error.stack).split('\n')[1];
      if (frame) message += ' @' + frame.trim();
    }
    return message;
  }

  function requireNgl() {
    if (!window.NGL) throw new Error('NGL is not loaded');
  }

  /** A Blob URL for text, plus the revoke to run once NGL has read it. */
  function objectUrlFor(text, mimeType) {
    var blob = new Blob([text], { type: mimeType || 'text/plain' });
    var url = URL.createObjectURL(blob);
    return { url: url, revoke: function () { URL.revokeObjectURL(url); } };
  }

  /**
   * Fits a stage to whatever it is holding.
   *
   * Guarded, and never called on a frame change: `autoView()` derives its
   * framing from the canvas size, so calling it before Flutter has laid the
   * platform view out fits the camera to nothing and — with an orthographic
   * camera — renders a completely black pane.
   */
  function safeAutoView(stage, component, attempts) {
    if (!stage || !stage.viewer) return;
    var tries = typeof attempts === 'number' ? attempts : 0;
    try {
      if (typeof stage.handleResize === 'function') {
        stage.handleResize();
      }
      var w = stage.viewer.width || 0;
      var h = stage.viewer.height || 0;
      if (w < 10 || h < 10) {
        // Persist target so ResizeObserver / visibilitychange can flush even after rAF cap
        stage.__qfPendingAutoView = component || stage.__qfPendingAutoView || true;
        if (tries < 30) {
          requestAnimationFrame(function () {
            safeAutoView(stage, component, tries + 1);
          });
        }
        return;
      }
      var target = component || (stage.__qfPendingAutoView !== true ? stage.__qfPendingAutoView : null);
      stage.__qfPendingAutoView = null;
      if (target && typeof target.autoView === 'function') {
        target.autoView(0);
      } else if (typeof stage.autoView === 'function') {
        stage.autoView(0);
      }
      // Tighten NGL's generous default bounding-sphere padding so molecules fill ~65-75% of viewport height
      if (stage.viewer && stage.viewer.camera && stage.viewer.camera.isPerspectiveCamera) {
        var cam = stage.viewer.camera;
        if (cam.position && typeof cam.position.multiplyScalar === 'function') {
          cam.position.multiplyScalar(0.62);
          cam.updateProjectionMatrix();
        }
      }
      if (typeof stage.viewer.requestRender === 'function') {
        stage.viewer.requestRender();
      }
    } catch (error) {
      lastError = describe(error);
    }
  }

  function flushPendingAutoView(stage) {
    if (!stage || !stage.__qfPendingAutoView) return;
    var target = stage.__qfPendingAutoView === true ? null : stage.__qfPendingAutoView;
    safeAutoView(stage, target, 0);
  }

  /**
   * Loads SDF text into a stage.
   *
   * @param {object} stage      an NGL.Stage
   * @param {string} sdfText    one model, or several separated by `$$$$`
   * @param {object} options    { asTrajectory, representation, colorScheme,
   *                              radiusScale, aspectRatio, autoView }
   * @returns {Promise<object>} a summary, never a bare component, so the caller
   *                            has something to assert on
   */
  function sanitizeSdfCoords(sdfText) {
    if (!sdfText) return '';
    return String(sdfText).replace(/\b(?:NaN|Infinity|-Infinity)\b/gi, '   0.0000');
  }

  async function loadSdf(stage, sdfText, options) {
    requireNgl();
    var settings = options || {};
    var handle = objectUrlFor(sanitizeSdfCoords(sdfText));
    try {
      var loadParams = {
        ext: 'sdf',
        defaultRepresentation: false,
        asTrajectory: settings.asTrajectory === true,
        // A worker build would make the geometry arrive later than the first
        // frame in a headless browser, and the structures here are tiny.
        useWorker: false,
      };

      var component = await stage.loadFile(handle.url, loadParams);

      // Frames exist after an asTrajectory load, but no player does until
      // addTrajectory() is called — see the header note.
      if (loadParams.asTrajectory && typeof component.addTrajectory === 'function') {
        component.addTrajectory();
      }

      if (settings.representation) {
        addRepresentation(component, settings);
      }
      if (settings.autoView !== false) {
        safeAutoView(stage, component);
      }

      var player = component.trajList && component.trajList[0]
        ? component.trajList[0] : null;

      loadSeq += 1;
      lastStage = stage;
      lastComponent = component;
      lastLoad = {
        seq: loadSeq,
        atoms: component.structure.atomCount,
        bonds: component.structure.bondCount,
        structureFrames: component.structure.frames ? component.structure.frames.length : 0,
        hasPlayer: !!player,
        frameCount: player && player.trajectory ? player.trajectory.frameCount : null,
        representation: settings.representation || null,
        colorScheme: settings.colorScheme || null,
        stageWidth: (stage.viewer && stage.viewer.width) || null,
        stageHeight: (stage.viewer && stage.viewer.height) || null,
      };
      lastError = null;
      return { component: component, summary: lastLoad };
    } catch (error) {
      lastError = describe(error);
      throw error;
    } finally {
      handle.revoke();
    }
  }

  /**
   * Loads an MD simulation natively using remote URLs for topology (PDB) and trajectory (DCD).
   */
  async function loadRemoteMd(stage, pdbUrl, dcdUrl, options) {
    requireNgl();
    var settings = options || {};
    try {
      var loadParams = { defaultRepresentation: false };
      var component = await stage.loadFile(pdbUrl, loadParams);

      if (dcdUrl) {
        await component.addTrajectory(dcdUrl);
      }

      if (settings.representation) {
        addRepresentation(component, settings);
      }
      if (settings.autoView !== false) {
        safeAutoView(stage, component);
      }

      var player = component.trajList && component.trajList[0] ? component.trajList[0] : null;

      loadSeq += 1;
      lastStage = stage;
      lastComponent = component;
      lastLoad = {
        seq: loadSeq,
        atoms: component.structure.atomCount,
        bonds: component.structure.bondCount,
        hasPlayer: !!player,
        frameCount: player && player.trajectory ? player.trajectory.frameCount : null,
        representation: settings.representation || null,
        colorScheme: settings.colorScheme || null,
      };
      lastError = null;
      return { component: component, summary: lastLoad };
    } catch (error) {
      lastError = describe(error);
      throw error;
    }
  }

  /** Adds the requested representation, replacing anything already present. */
  function _hasProteinCalphas(component) {
    try {
      var st = component && component.structure;
      if (!st || typeof st.eachAtom !== 'function') return false;
      var found = false;
      st.eachAtom(function (ap) {
        if (ap.atomname === 'CA') {
          found = true;
        }
      });
      return found;
    } catch (_) {
      return false;
    }
  }

  function addRepresentation(component, settings) {
    var repr = settings.representation || 'ball+stick';
    var params = {
      colorScheme: settings.colorScheme || 'element',
    };
    // Fallback for Backbone / Cartoon on .xyz trajectories lacking CA protein records
    if ((repr === 'backbone' || repr === 'cartoon' || repr === 'ribbon') && !_hasProteinCalphas(component)) {
      repr = 'licorice';
      params.sele = 'not _H';
      params.radiusScale = 0.45;
      params.multipleBond = false;
    } else {
      if (settings.radiusScale !== undefined) params.radiusScale = settings.radiusScale;
      if (settings.aspectRatio !== undefined) params.aspectRatio = settings.aspectRatio;
      if (settings.multipleBond !== undefined) params.multipleBond = settings.multipleBond;
    }
    if (settings.quality !== undefined) params.quality = settings.quality;
    params.disableImpostor = false;

    component.addRepresentation(repr, params);
    return true;
  }

  /**
   * Hot-swaps representations in-place: adds the new representation first,
   * requests a render frame, and only then removes the previous ones so there
   * is zero blank black flash and camera orientation stays preserved.
   */
  function replaceRepresentation(component, settings) {
    if (!component) return false;
    try {
      var oldReprs = Array.isArray(component.reprList) ? component.reprList.slice() : [];
      var ok = addRepresentation(component, settings || {});
      if (component.stage && component.stage.viewer && typeof component.stage.viewer.requestRender === 'function') {
        component.stage.viewer.requestRender();
      }
      for (var i = 0; i < oldReprs.length; i++) {
        if (typeof component.removeRepresentation === 'function') {
          component.removeRepresentation(oldReprs[i]);
        }
      }
      if (oldReprs.length === 0 && typeof component.removeAllRepresentations === 'function' && !ok) {
        component.removeAllRepresentations();
      }
      return ok;
    } catch (error) {
      lastError = describe(error);
      return false;
    }
  }

  /**
   * Registers the Avogadro element palette as an NGL colour scheme.
   *
   * @param {Object<number, number>} table atomic number -> 0xRRGGBB
   * @returns {string} the scheme id to pass as `colorScheme`
   */
  function registerAvogadroScheme(table) {
    requireNgl();
    var colours = table || {};
    var fallback = 0x7F7F7F;
    // A function, not source text: `addScheme('...')` throws
    // "TypeError: e.call is not a function" on NGL 2.5.0.
    var scheme = function () {
      this.atomColor = function (atom) {
        var colour = colours[atom.atomicNumber];
        return colour === undefined ? fallback : colour;
      };
    };
    return window.NGL.ColormakerRegistry.addScheme(scheme);
  }

  /** Moves a trajectory to an absolute 0-based frame. */
  function setFrame(component, frame) {
    if (!component || !component.trajList || !component.trajList.length) return false;
    var player = component.trajList[0];
    try {
      if (typeof player.setFrame === 'function') {
        player.setFrame(frame);
      } else if (player.trajectory) {
        player.trajectory.frame = frame;
      } else {
        return false;
      }
      frameSeq += 1;
      lastError = null;
      return true;
    } catch (error) {
      lastError = describe(error);
      return false;
    }
  }

  /**
   * Removes a component and frees its buffers.
   *
   * `Stage.removeComponent` already calls `component.dispose()` itself —
   * `removeComponent(e){ ... e.dispose(); ... }` — so disposing again here is a
   * double-dispose: the second call walks signals whose listener arrays have
   * already been cleared and throws `TypeError: Cannot read properties of
   * undefined (reading 'length')` from inside `Signal._indexOfListener`, with
   * nothing in the message pointing at the removal. The disposable is therefore
   * left entirely to NGL.
   */
  /**
   * Draws numbered badges at bond midpoints, as 3D text that rotates with the
   * molecule.
   *
   * Every signature detail here was measured, because the obvious call throws:
   *
   *   * `Shape.addLabel` is **deprecated and misdescribes its own signature**:
   *     `addLabel(e,t,i,n){ console.warn("Shape.addLabel is deprecated, use
   *     .addText instead"); return this.addText(e,t,i,n) }`. It forwards its
   *     arguments unchanged, so despite the name its order is really
   *     `(position, color, size, text)`.
   *   * The real method is `Shape.addText(position, color, size, text)`.
   *   * The colour must be an **array** `[r, g, b]`. A hex string *or a bare
   *     number* falls through `valueToShape`'s colour branch to
   *     `buffer.push.apply(buffer, colour)`, and `Function.prototype.apply`
   *     rejects a primitive with "CreateListFromArrayLike called on non-object".
   *     A position array is fine — the same branch pushes arrays happily.
   *
   * Colours are given as 0..1 sRGB fractions, which is what NGL's colour buffers
   * hold: its own `element` scheme leaves `#909090` in the buffer as 0.5647.
   *
   * The camera is deliberately not re-fitted. Badges appear and disappear as the
   * user toggles them, and calling `autoView()` here would yank the view on every
   * frame change.
   *
   * @param {object} stage          an NGL.Stage
   * @param {object|null} previous  the badge component to remove, or null
   * @param {Float32Array} positions flat x,y,z per label
   * @param {Int32Array} indices     the 1-based number to print per label
   * @returns {object|null} the new component, or null when there is nothing to draw
   */
  function setBondLabels(stage, previous, positions, indices) {
    badgeCallCount += 1;
    if (previous) removeComponent(stage, previous);
    if (!stage || !indices || !indices.length) return null;

    try {
      var shape = new window.NGL.Shape('bond-badges');
      var bgColour = [0.05, 0.08, 0.14]; // Dark slate backing disc for maximum contrast
      var textColour = [0.0, 0.90, 1.0]; // Bright cyan (#00E5FF)
      var markerRadius = 0.28; // 0.28 Å sphere
      var labelSize = 0.55;    // 0.55 Å text

      for (var i = 0; i < indices.length; i++) {
        var pos = [positions[i * 3], positions[i * 3 + 1], positions[i * 3 + 2]];
        shape.addSphere(pos, bgColour, markerRadius);
        shape.addText(pos, textColour, labelSize, '#' + String(indices[i]));
      }

      var component = stage.addComponentFromObject(shape);
      component.addRepresentation('buffer', {
        depthTest: false,
        opacity: 0.95,
      });
      if (stage.viewer && typeof stage.viewer.requestRender === 'function') {
        stage.viewer.requestRender();
      }
      badgeSeq += 1;
      lastBadges = { seq: badgeSeq, count: indices.length };
      lastError = null;
      return component;
    } catch (error) {
      lastError = describe(error);
      return null;
    }
  }

  function removeComponent(stage, component) {
    if (!stage || !component) return;
    try {
      stage.removeComponent(component);
    } catch (error) {
      lastError = describe(error);
    }
  }

  /**
   * The viewer's current orientation, as 16 column-major doubles.
   *
   * This is what lets a Flutter-drawn axes triad follow the WebGL camera: NGL
   * 2.5.0 has no orientation widget of its own (`setParameters({axes:true})` is
   * ignored and `NGL.Axes` is undefined), so the triad has to be drawn outside
   * the canvas and kept in step from here.
   */
  function cameraOrientation(stage) {
    if (!stage || !stage.viewerControls
        || typeof stage.viewerControls.getOrientation !== 'function') {
      return null;
    }
    try {
      var elements = stage.viewerControls.getOrientation();
      if (!elements || elements.length === undefined) return null;
      return Array.prototype.slice.call(elements);
    } catch (error) {
      lastError = describe(error);
      return null;
    }
  }

  /**
   * Initializes or requests an immersive-vr WebXR session for the active NGL Stage.
   * Enables students to walk through transition state trajectories with 6DoF head tracking.
   */
  async function requestWebXRSession(stage) {
    if (typeof navigator === 'undefined' || !navigator.xr) {
      console.warn("WebXR is not supported by this browser or operating environment.");
      return { supported: false, active: false, reason: "navigator.xr unavailable" };
    }
    var targetStage = stage || lastStage;
    if (!targetStage || !targetStage.viewer || !targetStage.viewer.renderer) {
      return { supported: false, active: false, reason: "No active WebGL stage" };
    }
    var renderer = targetStage.viewer.renderer;
    try {
      var isSupported = await navigator.xr.isSessionSupported('immersive-vr');
      if (!isSupported) {
        return { supported: false, active: false, reason: "immersive-vr not supported on device" };
      }
      if (renderer.xr) {
        renderer.xr.enabled = true;
      }
      var session = await navigator.xr.requestSession('immersive-vr', {
        optionalFeatures: ['local-floor', 'bounded-floor', 'hand-tracking']
      });
      if (renderer.xr && typeof renderer.xr.setSession === 'function') {
        await renderer.xr.setSession(session);
      }
      console.log("✨ WebXR Immersive Anatomy Session Started successfully!");
      return { supported: true, active: true, session: session };
    } catch (err) {
      console.warn("Failed to initiate WebXR session:", err);
      return { supported: true, active: false, error: String(err) };
    }
  }

  window.QuantumForgeNgl = {
    available: typeof window.NGL !== 'undefined',
    version: (window.NGL && window.NGL.version) ? window.NGL.version : null,

    loadSdf: loadSdf,
    loadRemoteMd: loadRemoteMd,
    registerAvogadroScheme: registerAvogadroScheme,
    acquireStage: acquireStage,
    releaseStage: releaseStage,
    setFrame: setFrame,
    setBondLabels: setBondLabels,
    removeComponent: removeComponent,
    cameraOrientation: cameraOrientation,
    requestWebXRSession: requestWebXRSession,
    isWebXRSupported: function () {
      return typeof navigator !== 'undefined' && !!navigator.xr;
    },
    addRepresentation: function (component, settings) {
      try {
        return addRepresentation(component, settings || {});
      } catch (error) {
        lastError = describe(error);
        return false;
      }
    },
    replaceRepresentation: replaceRepresentation,
    setQualityBudget: function (stage, budget) {
      if (!stage) return false;
      try {
        if (stage.viewer && stage.viewer.renderer) {
          var r = stage.viewer.renderer;
          if (budget && budget.maxWebGlPixelRatio) {
            r.setPixelRatio(Math.min(window.devicePixelRatio || 1, budget.maxWebGlPixelRatio));
          }
        }
        if (stage.viewer && typeof stage.viewer.requestRender === 'function') {
          stage.viewer.requestRender();
        }
        return true;
      } catch (e) {
        lastError = describe(e);
        return false;
      }
    },
    autoView: function (stage, component) { safeAutoView(stage, component); },
    flushPendingAutoView: flushPendingAutoView,

    /** Summary of the last structure handed to NGL. */
    lastLoadInfo: function () { return lastLoad; },
    /** The stage the last load went into, with its scene parameters read back. */
    lastStageInfo: function () {
      if (!lastStage) return null;
      var params = (lastStage.viewer && lastStage.viewer.parameters) || {};
      var renderer = lastStage.viewer ? lastStage.viewer.renderer : null;
      return {
        components: lastStage.compList ? lastStage.compList.length : null,
        width: (lastStage.viewer && lastStage.viewer.width) || null,
        height: (lastStage.viewer && lastStage.viewer.height) || null,
        cameraType: (lastStage.viewer && lastStage.viewer.camera)
          ? lastStage.viewer.camera.type : null,
        zoom: (lastStage.viewer && lastStage.viewer.camera)
          ? lastStage.viewer.camera.zoom : null,
        clipNear: params.clipNear,
        clipFar: params.clipFar,
        fogNear: params.fogNear,
        fogFar: params.fogFar,
        sampleLevel: params.sampleLevel,
        backgroundColor: params.backgroundColor,
        // Quality settings live on the viewer rather than in `parameters`.
        // three.js's own getPixelRatio() is the honest read-back: a
        // `parameters.pixelRatio` could be recorded without the backing store
        // having been resized, which is the whole point of setting it.
        pixelRatio: (renderer && typeof renderer.getPixelRatio === 'function')
          ? renderer.getPixelRatio()
          : ((lastStage.viewer && lastStage.viewer.pixelRatio) || null),
        devicePixelRatio: window.devicePixelRatio || null,
        antialiasRequested: params.antialias,
        antialiasActual: renderer ? renderer.getContext().getContextAttributes().antialias : null,
      };
    },
    /** How many frames have been applied, i.e. proof of scrubbing. */
    frameApplyCount: function () { return frameSeq; },
    /** Summary of the last badge set drawn, or null when badges are off. */
    lastBadgeInfo: function () { return lastBadges; },
    /** How many times setBondLabels was entered, i.e. bisects Dart vs NGL. */
    badgeCallInfo: function () { return badgeCallCount; },
    lastErrorInfo: function () { return lastError; },
    lastComponentInfo: function () {
      if (!lastComponent) return null;
      return {
        atoms: lastComponent.structure.atomCount,
        bonds: lastComponent.structure.bondCount,
        representations: lastComponent.reprList ? lastComponent.reprList.length : null,
        currentFrame: (lastComponent.trajList && lastComponent.trajList[0]
          && lastComponent.trajList[0].trajectory)
          ? lastComponent.trajList[0].trajectory.frame : null,
      };
    },
  };
}());
