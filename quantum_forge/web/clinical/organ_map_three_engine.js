/**
 * Quantum Forge — Multi-Organ 3D WebGL Physics Twin Engine (organ_map_three_engine.js)
 * Self-healing THREE loader, self-contained damped Orbit/Zoom/Pan,
 * Procedural Wet-Tissue PBR shaders, Mass-Spring-Damper viscoelastic recoil,
 * 120-frame physiological kinematics, PK biodistribution particles, and 3D leader-line tags.
 * Educational Simulation Only — 7-Pillar SaMD Legal Shield.
 */
(function (global) {
  'use strict';

  var _instances = {};
  var _threeLoadingPromise = null;

  function ensureThreeLoaded() {
    if (typeof global.THREE !== 'undefined') {
      return Promise.resolve(global.THREE);
    }
    if (_threeLoadingPromise) return _threeLoadingPromise;
    _threeLoadingPromise = new Promise(function (resolve, reject) {
      try {
        var script = document.createElement('script');
        script.src = new URL('cardiac/three.min.js', document.baseURI).href;
        script.async = true;
        script.onload = function () {
          resolve(global.THREE);
        };
        script.onerror = function (err) {
          reject(err);
        };
        document.head.appendChild(script);
      } catch (e) {
        reject(e);
      }
    });
    return _threeLoadingPromise;
  }

  function createProceduralTissueTextures() {
    var size = 512;
    var albedoCanvas = document.createElement('canvas');
    albedoCanvas.width = size;
    albedoCanvas.height = size;
    var actx = albedoCanvas.getContext('2d');

    var roughCanvas = document.createElement('canvas');
    roughCanvas.width = size;
    roughCanvas.height = size;
    var rctx = roughCanvas.getContext('2d');

    var normalCanvas = document.createElement('canvas');
    normalCanvas.width = size;
    normalCanvas.height = size;
    var nctx = normalCanvas.getContext('2d');

    actx.fillStyle = '#e29e9e';
    actx.fillRect(0, 0, size, size);
    rctx.fillStyle = '#383838';
    rctx.fillRect(0, 0, size, size);
    nctx.fillStyle = 'rgb(128,128,255)';
    nctx.fillRect(0, 0, size, size);

    for (var i = 0; i < 240; i++) {
      var x = (Math.sin(i * 12.9898) * 0.5 + 0.5) * size;
      var y = (Math.cos(i * 78.233) * 0.5 + 0.5) * size;
      var r = 8 + (i % 18);
      actx.fillStyle = i % 2 === 0 ? 'rgba(180, 75, 82, 0.12)' : 'rgba(255, 210, 210, 0.10)';
      actx.beginPath();
      actx.arc(x, y, r, 0, Math.PI * 2);
      actx.fill();

      rctx.fillStyle = i % 3 === 0 ? 'rgba(30,30,30,0.18)' : 'rgba(95,95,95,0.12)';
      rctx.beginPath();
      rctx.arc(x, y, r * 0.8, 0, Math.PI * 2);
      rctx.fill();

      nctx.strokeStyle = i % 2 === 0 ? 'rgba(155,140,255,0.24)' : 'rgba(105,115,255,0.24)';
      nctx.lineWidth = 1.5;
      nctx.beginPath();
      nctx.moveTo(x, y);
      nctx.quadraticCurveTo(x + 14, y - 10, x + 28, y + 8);
      nctx.stroke();
    }

    var albedoTex = new THREE.CanvasTexture(albedoCanvas);
    var roughTex = new THREE.CanvasTexture(roughCanvas);
    var normalTex = new THREE.CanvasTexture(normalCanvas);
    albedoTex.wrapS = albedoTex.wrapT = THREE.RepeatWrapping;
    roughTex.wrapS = roughTex.wrapT = THREE.RepeatWrapping;
    normalTex.wrapS = normalTex.wrapT = THREE.RepeatWrapping;

    return { albedo: albedoTex, roughness: roughTex, normal: normalTex };
  }

  function OrganMapThreeInstance(containerId, options) {
    this.containerId = containerId;
    this.container = document.getElementById(containerId);
    this.options = options || {};
    this.disposed = false;
    this.renderMode = this.options.renderMode || 'photorealistic';
    this.showTags = this.options.showTags !== false;
    this.cutawayDepth = 0.0;
    this.selectedOrgan = typeof this.options.selectedOrgan === 'number' ? this.options.selectedOrgan : 1;
    this.highlightedOrgans = Array.isArray(this.options.highlightedOrgans) ? this.options.highlightedOrgans : [];
    this.onOrganSelected = null;

    // Self-contained spherical camera state (works with or without THREE.OrbitControls)
    this.spherical = { theta: 0.08, phi: 1.48, radius: 7.4 };
    this.lookAtTarget = null;
    this.cameraAnim = null;
    this.focusedOrgan = null;
    this.timeScale = 1.0;
    this.paused = false;
    this.simTime = 0.0;

    this.state = {
      heartRate: 74,
      respiratoryRate: 16,
      lvef: 60,
      egfr: 95,
      occupancy: 0.78,
      dose: 1.0,
      cyp: 'EM',
      hepatic: 'A',
      species: 'Human',
      route: 'Oral',
      toxicAlert: false,
      antidoteActive: false
    };

    this.organMeshes = {};
    this.organSpring = {};
    this.organBasePos = {};
    this.organMaterials = {};
    this.organBaseColors = {
      0: 0xe3a5a9, // Brain
      1: 0xe49688, // Stomach & Gastric Mucosa
      2: 0x8d342d, // Liver
      3: 0xb02832, // Heart & Vascular
      4: 0x9b3337, // Kidneys
      5: 0xeb98a1, // Lungs
      6: 0xd98270  // Pancreas
    };
    this.organNames = {
      0: 'Brain & CNS',
      1: 'Stomach & Gastric Mucosa',
      2: 'Liver (CYP450)',
      3: 'Heart & Aorta',
      4: 'Kidneys (eGFR)',
      5: 'Lungs (Alveolar)',
      6: 'Pancreas (Endocrine)'
    };

    var self = this;
    ensureThreeLoaded().then(function () {
      if (!self.disposed) {
        self._initSceneWithRetry(0);
      }
    });
  }

  OrganMapThreeInstance.prototype._initSceneWithRetry = function (attempt) {
    if (this.disposed) return;
    if (!this.container) {
      this.container = document.getElementById(this.containerId);
    }
    var w = this.container ? this.container.clientWidth : 0;
    var h = this.container ? this.container.clientHeight : 0;
    if ((!w || !h || w < 10 || h < 10) && attempt < 120) {
      var self = this;
      requestAnimationFrame(function () {
        self._initSceneWithRetry(attempt + 1);
      });
      return;
    }
    this._initScene();
  };

  OrganMapThreeInstance.prototype._initScene = function () {
    if (!this.container || typeof THREE === 'undefined') return;
    var self = this;
    this.container.style.position = 'relative';
    this.container.style.width = '100%';
    this.container.style.height = '100%';
    this.container.style.minHeight = '400px';

    var w = Math.max(this.container.clientWidth || 420, 240);
    var h = Math.max(this.container.clientHeight || 460, 320);

    this.scene = new THREE.Scene();
    this.scene.background = new THREE.Color(0x0b1324);

    this.camera = new THREE.PerspectiveCamera(42, w / h, 0.1, 60);
    this.lookAtTarget = new THREE.Vector3(0, 0.15, 0);
    this.targetLookAt = new THREE.Vector3(0, 0.15, 0);
    this._syncCameraFromSpherical();

    this.renderer = new THREE.WebGLRenderer({
      antialias: true,
      alpha: false,
      preserveDrawingBuffer: true,
      powerPreference: 'high-performance'
    });
    this.renderer.setClearColor(0x0b1324, 1);
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2.0));
    this.renderer.setSize(w, h, false);
    this.renderer.localClippingEnabled = true;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.28;

    this.container.innerHTML = '';
    this.renderer.domElement.style.position = 'absolute';
    this.renderer.domElement.style.inset = '0';
    this.renderer.domElement.style.width = '100%';
    this.renderer.domElement.style.height = '100%';
    this.renderer.domElement.style.display = 'block';
    this.container.appendChild(this.renderer.domElement);

    // 3D Projected Tag Overlay
    this.tagOverlay = document.createElement('div');
    this.tagOverlay.style.position = 'absolute';
    this.tagOverlay.style.inset = '0';
    this.tagOverlay.style.pointerEvents = 'none';
    this.tagOverlay.style.overflow = 'hidden';
    this.container.appendChild(this.tagOverlay);
    this._createTagElements();

    // WebGL context-loss recovery
    this.renderer.domElement.addEventListener('webglcontextlost', function (e) {
      e.preventDefault();
    });
    this.renderer.domElement.addEventListener('webglcontextrestored', function () {
      self.handleResize();
    });

    // High-contrast studio lighting
    this.scene.add(new THREE.HemisphereLight(0xe8f4ff, 0x2a1820, 1.35));
    var key = new THREE.DirectionalLight(0xfff7f0, 1.55);
    key.position.set(4, 6, 6);
    this.scene.add(key);
    var rim = new THREE.DirectionalLight(0x38bdf8, 0.95);
    rim.position.set(-5, 3, -4);
    this.scene.add(rim);
    var fill = new THREE.PointLight(0xff8899, 0.85, 20);
    fill.position.set(0, -2.5, 4.5);
    this.scene.add(fill);

    // Subtle anatomical grid floor
    var grid = new THREE.GridHelper(6.5, 16, 0x1e3a5f, 0x11223a);
    grid.position.y = -2.25;
    this.scene.add(grid);

    this.clipPlane = new THREE.Plane(new THREE.Vector3(0, 0, -1), 10.0);
    this.textures = createProceduralTissueTextures();
    this._buildAnatomicalTwin();
    this._buildPkParticles();
    this._bindPointerInteractions();

    if (window.ResizeObserver) {
      this.resizeObserver = new ResizeObserver(function () {
        self.handleResize();
      });
      this.resizeObserver.observe(this.container);
    }

    this.applyRenderMode(this.renderMode);
    this.renderer.render(this.scene, this.camera);
    this._startLoop();
  };

  OrganMapThreeInstance.prototype._syncCameraFromSpherical = function () {
    if (!this.camera || !this.lookAtTarget) return;
    var s = this.spherical;
    var sinPhi = Math.sin(s.phi);
    var x = this.lookAtTarget.x + s.radius * sinPhi * Math.sin(s.theta);
    var y = this.lookAtTarget.y + s.radius * Math.cos(s.phi);
    var z = this.lookAtTarget.z + s.radius * sinPhi * Math.cos(s.theta);
    this.camera.position.set(x, y, z);
    this.camera.lookAt(this.lookAtTarget);
  };

  OrganMapThreeInstance.prototype._makeOrganMaterial = function (organKey, hexColor) {
    var mat = new THREE.MeshPhysicalMaterial({
      color: hexColor,
      map: this.textures.albedo,
      normalMap: this.textures.normal,
      roughnessMap: this.textures.roughness,
      roughness: 0.28,
      metalness: 0.04,
      clearcoat: 0.90,
      clearcoatRoughness: 0.14,
      clippingPlanes: [this.clipPlane],
      clipShadows: true,
      side: THREE.DoubleSide
    });
    this.organMaterials[organKey] = mat;
    return mat;
  };

  OrganMapThreeInstance.prototype._registerOrgan = function (key, mesh, pos) {
    mesh.userData.organIndex = key;
    mesh.renderOrder = 1;
    mesh.traverse(function (child) {
      if (child.isMesh) {
        child.userData.organIndex = key;
        child.renderOrder = 1;
      }
    });
    mesh.position.copy(pos);
    this.scene.add(mesh);
    this.organMeshes[key] = mesh;
    this.organBasePos[key] = pos.clone();
    this.organSpring[key] = { dx: 0, dy: 0, dz: 0, vx: 0, vy: 0, vz: 0, pulseAmp: 0 };
  };

  OrganMapThreeInstance.prototype._buildHumanBodyShell = function () {
    var bodyGroup = new THREE.Group();

    var shellMat = new THREE.MeshPhysicalMaterial({
      color: 0x38bdf8,
      emissive: 0x0ea5e9,
      emissiveIntensity: 0.22,
      roughness: 0.22,
      metalness: 0.05,
      clearcoat: 0.85,
      clearcoatRoughness: 0.2,
      transparent: true,
      opacity: 0.16,
      depthWrite: false,
      side: THREE.DoubleSide
    });

    // 1. Cranial Vault, Face Contour & Neck (y = +1.35 to +2.42)
    var craniumGeo = new THREE.SphereGeometry(0.49, 28, 22);
    craniumGeo.scale(0.92, 1.12, 1.05);
    var cranium = new THREE.Mesh(craniumGeo, shellMat);
    cranium.position.set(0, 2.00, 0.02);
    cranium.renderOrder = 3;
    bodyGroup.add(cranium);

    var jawGeo = new THREE.CylinderGeometry(0.32, 0.22, 0.42, 24);
    var jaw = new THREE.Mesh(jawGeo, shellMat);
    jaw.position.set(0, 1.62, 0.08);
    jaw.renderOrder = 3;
    bodyGroup.add(jaw);

    var neckGeo = new THREE.CylinderGeometry(0.21, 0.26, 0.44, 24);
    var neck = new THREE.Mesh(neckGeo, shellMat);
    neck.position.set(0, 1.36, 0.0);
    neck.renderOrder = 3;
    bodyGroup.add(neck);

    // 2. Sculpted Human Torso Shell (LatheGeometry from pelvis y=-1.75 to shoulders y=+1.16)
    var torsoPoints = [
      new THREE.Vector2(0.01, -1.78),
      new THREE.Vector2(0.86, -1.65),
      new THREE.Vector2(0.92, -1.32),
      new THREE.Vector2(0.78, -0.78),
      new THREE.Vector2(0.84, -0.20),
      new THREE.Vector2(0.98, 0.45),
      new THREE.Vector2(1.06, 0.92),
      new THREE.Vector2(0.76, 1.16),
      new THREE.Vector2(0.26, 1.24)
    ];
    var torsoGeo = new THREE.LatheGeometry(torsoPoints, 36);
    torsoGeo.scale(1.16, 1.0, 0.62);
    var torsoShell = new THREE.Mesh(torsoGeo, shellMat);
    torsoShell.renderOrder = 3;
    bodyGroup.add(torsoShell);

    // Deltoid / Shoulder Caps + Clavicle Arches
    var shoulderGeo = new THREE.SphereGeometry(0.34, 20, 16);
    [-1, 1].forEach(function (side) {
      var cap = new THREE.Mesh(shoulderGeo, shellMat);
      cap.scale.set(1.15, 0.95, 0.85);
      cap.position.set(side * 1.12, 0.98, -0.02);
      cap.renderOrder = 3;
      bodyGroup.add(cap);

      var clavCurve = new THREE.CatmullRomCurve3([
        new THREE.Vector3(side * 0.08, 1.12, 0.34),
        new THREE.Vector3(side * 0.52, 1.16, 0.24),
        new THREE.Vector3(side * 1.02, 1.06, 0.0)
      ]);
      var clavMesh = new THREE.Mesh(
        new THREE.TubeGeometry(clavCurve, 16, 0.032, 8, false),
        new THREE.MeshStandardMaterial({
          color: 0xbae6fd,
          emissive: 0x38bdf8,
          emissiveIntensity: 0.25,
          transparent: true,
          opacity: 0.36,
          depthWrite: false
        })
      );
      clavMesh.renderOrder = 2;
      bodyGroup.add(clavMesh);
    });

    // 3. Thoracic Ribcage (10 pairs of costal arches + Sternum + Diaphragm Dome)
    var boneMat = new THREE.MeshStandardMaterial({
      color: 0xbae6fd,
      emissive: 0x0284c7,
      emissiveIntensity: 0.18,
      roughness: 0.35,
      transparent: true,
      opacity: 0.32,
      depthWrite: false
    });

    var sternumGeo = new THREE.CylinderGeometry(0.075, 0.055, 0.78, 12);
    sternumGeo.scale(1.0, 1.0, 0.45);
    var sternum = new THREE.Mesh(sternumGeo, boneMat);
    sternum.position.set(0, 0.68, 0.52);
    sternum.renderOrder = 2;
    bodyGroup.add(sternum);

    for (var r = 0; r < 10; r++) {
      var frac = r / 9.0;
      var ry = 1.02 - frac * 0.82;
      var rx = 0.62 + Math.sin(frac * Math.PI * 0.82) * 0.36;
      var rzFront = 0.48 + Math.sin(frac * Math.PI * 0.75) * 0.08;
      var antEnd = r < 7 ? 0.08 : 0.28 + (r - 7) * 0.14;
      [-1, 1].forEach(function (side) {
        var ribCurve = new THREE.CatmullRomCurve3([
          new THREE.Vector3(side * 0.08, ry + 0.04, -0.44),
          new THREE.Vector3(side * rx * 0.78, ry, -0.26),
          new THREE.Vector3(side * rx, ry - 0.05, 0.06),
          new THREE.Vector3(side * rx * 0.72, ry - 0.09, rzFront * 0.82),
          new THREE.Vector3(side * antEnd, ry - 0.10, rzFront)
        ]);
        var ribMesh = new THREE.Mesh(
          new THREE.TubeGeometry(ribCurve, 20, 0.022, 7, false),
          boneMat
        );
        ribMesh.renderOrder = 2;
        bodyGroup.add(ribMesh);
      });
    }

    // Diaphragm Dome
    var diaphGeo = new THREE.SphereGeometry(0.78, 24, 14, 0, Math.PI * 2, 0, Math.PI * 0.45);
    diaphGeo.scale(1.05, 0.36, 0.62);
    var diaphragm = new THREE.Mesh(diaphGeo, new THREE.MeshStandardMaterial({
      color: 0xfb7185,
      transparent: true,
      opacity: 0.16,
      depthWrite: false,
      side: THREE.DoubleSide
    }));
    diaphragm.position.set(0, 0.14, 0.02);
    diaphragm.renderOrder = 2;
    bodyGroup.add(diaphragm);

    // 4. Spinal Column (C1–L5 vertebral segments)
    var vertGeo = new THREE.CylinderGeometry(0.085, 0.09, 0.10, 12);
    for (var v = 0; v < 18; v++) {
      var vy = 1.42 - v * 0.155;
      var vz = -0.46 + Math.sin(v * 0.32) * 0.06;
      var vert = new THREE.Mesh(vertGeo, boneMat);
      vert.position.set(0, vy, vz);
      vert.renderOrder = 1;
      bodyGroup.add(vert);
    }

    // 5. Pelvis (Iliac Wings + Pelvic Ring)
    var iliacGeo = new THREE.TorusGeometry(0.32, 0.075, 10, 22, Math.PI * 1.15);
    [-1, 1].forEach(function (side) {
      var iliac = new THREE.Mesh(iliacGeo, boneMat);
      iliac.position.set(side * 0.48, -1.32, -0.04);
      iliac.rotation.set(0.35, side * 0.65, side * 0.45);
      iliac.renderOrder = 2;
      bodyGroup.add(iliac);
    });

    // 6. Systemic Major Vessels: Descending Aorta (crimson) & SVC/IVC (sapphire blue)
    var aortaMat = new THREE.MeshStandardMaterial({
      color: 0xef4444,
      emissive: 0x991b1b,
      emissiveIntensity: 0.35,
      roughness: 0.28,
      transparent: true,
      opacity: 0.88
    });
    var aortaCurve = new THREE.CatmullRomCurve3([
      new THREE.Vector3(-0.02, 0.72, 0.18),
      new THREE.Vector3(0.06, 0.96, 0.10),
      new THREE.Vector3(0.05, 0.78, -0.16),
      new THREE.Vector3(0.04, 0.12, -0.18),
      new THREE.Vector3(0.03, -0.65, -0.15),
      new THREE.Vector3(0.02, -1.25, -0.10)
    ]);
    var aorta = new THREE.Mesh(new THREE.TubeGeometry(aortaCurve, 32, 0.055, 10, false), aortaMat);
    aorta.renderOrder = 1;
    bodyGroup.add(aorta);

    var venaMat = new THREE.MeshStandardMaterial({
      color: 0x3b82f6,
      emissive: 0x1d4ed8,
      emissiveIntensity: 0.30,
      roughness: 0.28,
      transparent: true,
      opacity: 0.85
    });
    var venaCurve = new THREE.CatmullRomCurve3([
      new THREE.Vector3(-0.14, 1.18, 0.06),
      new THREE.Vector3(-0.14, 0.72, 0.10),
      new THREE.Vector3(-0.12, 0.08, -0.06),
      new THREE.Vector3(-0.11, -0.65, -0.08),
      new THREE.Vector3(-0.10, -1.25, -0.06)
    ]);
    var vena = new THREE.Mesh(new THREE.TubeGeometry(venaCurve, 28, 0.052, 10, false), venaMat);
    vena.renderOrder = 1;
    bodyGroup.add(vena);

    [-1, 1].forEach(function (side) {
      var iliacArt = new THREE.CatmullRomCurve3([
        new THREE.Vector3(0.02, -1.25, -0.10),
        new THREE.Vector3(side * 0.24, -1.55, -0.04),
        new THREE.Vector3(side * 0.36, -1.82, 0.02)
      ]);
      var artMesh = new THREE.Mesh(new THREE.TubeGeometry(iliacArt, 12, 0.036, 8, false), aortaMat);
      artMesh.renderOrder = 1;
      bodyGroup.add(artMesh);

      var iliacVein = new THREE.CatmullRomCurve3([
        new THREE.Vector3(-0.10, -1.25, -0.06),
        new THREE.Vector3(side * 0.20, -1.55, -0.02),
        new THREE.Vector3(side * 0.32, -1.82, 0.04)
      ]);
      var veinMesh = new THREE.Mesh(new THREE.TubeGeometry(iliacVein, 12, 0.034, 8, false), venaMat);
      veinMesh.renderOrder = 1;
      bodyGroup.add(veinMesh);
    });

    this.scene.add(bodyGroup);
    this.humanBodyShell = bodyGroup;
  };

  OrganMapThreeInstance.prototype._buildAnatomicalTwin = function () {
    this._buildHumanBodyShell();

    // 0: Brain
    var brainGroup = new THREE.Group();
    var brainMat = this._makeOrganMaterial(0, this.organBaseColors[0]);
    var hemiGeo = new THREE.SphereGeometry(0.46, 28, 22);
    hemiGeo.scale(0.85, 0.92, 1.18);
    var leftHemi = new THREE.Mesh(hemiGeo, brainMat);
    leftHemi.position.set(-0.22, 0, 0);
    leftHemi.userData.organIndex = 0;
    var rightHemi = new THREE.Mesh(hemiGeo, brainMat);
    rightHemi.position.set(0.22, 0, 0);
    rightHemi.userData.organIndex = 0;
    brainGroup.add(leftHemi, rightHemi);
    this._registerOrgan(0, brainGroup, new THREE.Vector3(0, 1.95, 0));

    // 5: Lungs
    var lungMat = this._makeOrganMaterial(5, this.organBaseColors[5]);
    var lungGroup = new THREE.Group();
    var lungGeo = new THREE.SphereGeometry(0.52, 24, 20);
    lungGeo.scale(0.75, 1.32, 0.85);
    var leftLung = new THREE.Mesh(lungGeo, lungMat);
    leftLung.position.set(-0.58, 0, -0.05);
    var rightLung = new THREE.Mesh(lungGeo, lungMat);
    rightLung.position.set(0.58, 0, -0.05);
    lungGroup.add(leftLung, rightLung);
    this._registerOrgan(5, lungGroup, new THREE.Vector3(0, 0.72, -0.05));
    this.lungGroup = lungGroup;

    // 3: Heart & Aortic Arch
    var heartGroup = new THREE.Group();
    var heartMat = this._makeOrganMaterial(3, this.organBaseColors[3]);
    var heartGeo = new THREE.SphereGeometry(0.34, 24, 20);
    heartGeo.scale(0.88, 1.15, 0.86);
    var heartCore = new THREE.Mesh(heartGeo, heartMat);
    heartCore.rotation.z = 0.28;
    heartCore.userData.organIndex = 3;
    var aortaCurve = new THREE.CatmullRomCurve3([
      new THREE.Vector3(0, 0.18, 0),
      new THREE.Vector3(0.08, 0.56, 0.05),
      new THREE.Vector3(-0.08, 0.50, -0.18),
      new THREE.Vector3(-0.05, -1.9, -0.22)
    ]);
    var aortaMesh = new THREE.Mesh(new THREE.TubeGeometry(aortaCurve, 28, 0.06, 10, false), heartMat);
    aortaMesh.userData.organIndex = 3;
    heartGroup.add(heartCore, aortaMesh);
    this._registerOrgan(3, heartGroup, new THREE.Vector3(0.14, 0.58, 0.28));

    // 2: Liver
    var liverMat = this._makeOrganMaterial(2, this.organBaseColors[2]);
    var liverGeo = new THREE.SphereGeometry(0.52, 26, 20);
    liverGeo.scale(1.25, 0.68, 0.85);
    var liverMesh = new THREE.Mesh(liverGeo, liverMat);
    liverMesh.rotation.z = -0.18;
    this._registerOrgan(2, liverMesh, new THREE.Vector3(-0.46, -0.12, 0.22));

    // 1: Stomach & Gastric Mucosa
    var giMat = this._makeOrganMaterial(1, this.organBaseColors[1]);
    var stomCurve = new THREE.CatmullRomCurve3([
      new THREE.Vector3(-0.18, 0.32, 0.05),
      new THREE.Vector3(0.26, 0.10, 0.14),
      new THREE.Vector3(0.12, -0.26, 0.10),
      new THREE.Vector3(-0.20, -0.22, 0.02)
    ]);
    var stomMesh = new THREE.Mesh(new THREE.TubeGeometry(stomCurve, 24, 0.19, 14, false), giMat);
    this._registerOrgan(1, stomMesh, new THREE.Vector3(0.34, -0.22, 0.24));

    // 6: Pancreas (Exocrine / Endocrine)
    var pancMat = this._makeOrganMaterial(6, this.organBaseColors[6]);
    var pancMesh = new THREE.Mesh(new THREE.CylinderGeometry(0.09, 0.09, 0.50, 12), pancMat);
    pancMesh.rotation.z = 1.42;
    this._registerOrgan(6, pancMesh, new THREE.Vector3(0.18, -0.44, 0.08));

    // 4: Bilateral Kidneys + Bladder
    var kidneyGroup = new THREE.Group();
    var kidneyMat = this._makeOrganMaterial(4, this.organBaseColors[4]);
    var kGeo = new THREE.SphereGeometry(0.22, 20, 16);
    kGeo.scale(0.75, 1.30, 0.68);
    var lk = new THREE.Mesh(kGeo, kidneyMat);
    lk.position.set(-0.52, 0.06, 0);
    lk.rotation.z = -0.15;
    lk.userData.organIndex = 4;
    var rk = new THREE.Mesh(kGeo, kidneyMat);
    rk.position.set(0.52, -0.04, 0);
    rk.rotation.z = 0.15;
    rk.userData.organIndex = 4;
    var bladder = new THREE.Mesh(new THREE.SphereGeometry(0.18, 16, 14), kidneyMat);
    bladder.position.set(0, -0.78, 0.16);
    bladder.userData.organIndex = 4;
    kidneyGroup.add(lk, rk, bladder);
    this._registerOrgan(4, kidneyGroup, new THREE.Vector3(0, -0.95, -0.20));
  };

  OrganMapThreeInstance.prototype._buildPkParticles = function () {
    var count = 90;
    var positions = new Float32Array(count * 3);
    var colors = new Float32Array(count * 3);
    this.particleSeeds = [];
    for (var i = 0; i < count; i++) {
      positions[i * 3] = (Math.random() - 0.5) * 1.5;
      positions[i * 3 + 1] = (Math.random() - 0.5) * 3.5;
      positions[i * 3 + 2] = (Math.random() - 0.5) * 0.8;
      colors[i * 3] = 0.0;
      colors[i * 3 + 1] = 0.9;
      colors[i * 3 + 2] = 1.0;
      this.particleSeeds.push({
        phase: Math.random() * Math.PI * 2,
        speed: 0.4 + Math.random() * 0.7,
        targetOrgan: i % 5
      });
    }
    var geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
    geo.setAttribute('color', new THREE.BufferAttribute(colors, 3));
    var mat = new THREE.PointsMaterial({
      size: 0.09,
      vertexColors: true,
      transparent: true,
      opacity: 0.9,
      blending: THREE.AdditiveBlending,
      depthWrite: false
    });
    this.pkPoints = new THREE.Points(geo, mat);
    this.scene.add(this.pkPoints);
  };

  OrganMapThreeInstance.prototype._bindPointerInteractions = function () {
    var self = this;
    var dom = this.renderer.domElement;
    var raycaster = new THREE.Raycaster();
    var pointer = new THREE.Vector2();
    var downPos = null;
    var dragging = false;
    var panMode = false;
    var prevPos = null;

    dom.addEventListener('contextmenu', function (e) { e.preventDefault(); });

    dom.addEventListener('pointerdown', function (e) {
      downPos = { x: e.clientX, y: e.clientY };
      prevPos = { x: e.clientX, y: e.clientY };
      dragging = true;
      panMode = e.button === 2 || e.shiftKey;
      self.cameraAnim = null;
    });

    dom.addEventListener('pointermove', function (e) {
      if (!dragging || !prevPos) return;
      var dx = e.clientX - prevPos.x;
      var dy = e.clientY - prevPos.y;
      prevPos = { x: e.clientX, y: e.clientY };
      self.cameraAnim = null;

      if (panMode) {
        self.lookAtTarget.x -= dx * 0.006;
        self.lookAtTarget.y += dy * 0.006;
      } else {
        self.spherical.theta -= dx * 0.008;
        self.spherical.phi = Math.max(0.35, Math.min(2.75, self.spherical.phi - dy * 0.008));
      }
      self._syncCameraFromSpherical();
    });

    dom.addEventListener('pointerup', function (e) {
      dragging = false;
      prevPos = null;
      if (!downPos) return;
      var dist = Math.hypot(e.clientX - downPos.x, e.clientY - downPos.y);
      downPos = null;
      if (dist > 6) return;

      var rect = dom.getBoundingClientRect();
      pointer.x = ((e.clientX - rect.left) / rect.width) * 2 - 1;
      pointer.y = -((e.clientY - rect.top) / rect.height) * 2 + 1;
      raycaster.setFromCamera(pointer, self.camera);

      var targets = Object.keys(self.organMeshes).map(function (k) { return self.organMeshes[k]; });
      var hits = raycaster.intersectObjects(targets, true);
      if (hits.length > 0) {
        var obj = hits[0].object;
        while (obj && obj.userData.organIndex === undefined && obj.parent) {
          obj = obj.parent;
        }
        if (obj && obj.userData.organIndex !== undefined) {
          var idx = obj.userData.organIndex;
          var sp = self.organSpring[idx];
          if (sp) {
            sp.vz -= 0.09;
            sp.pulseAmp = 0.14;
          }
          self.focusOrgan(idx);
          if (typeof self.onOrganSelected === 'function') {
            self.onOrganSelected(idx);
          }
        }
      }
    });

    dom.addEventListener('wheel', function (e) {
      e.preventDefault();
      self.cameraAnim = null;
      self.zoomBy(e.deltaY > 0 ? 1.08 : 0.92);
    }, { passive: false });

    dom.addEventListener('dblclick', function () {
      self.resetCamera();
    });
  };

  OrganMapThreeInstance.prototype._createTagElements = function () {
    this.tagNodes = {};
    this.leaderLines = {};
    var svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    svg.style.position = 'absolute';
    svg.style.inset = '0';
    svg.style.width = '100%';
    svg.style.height = '100%';
    svg.style.pointerEvents = 'none';
    this.tagOverlay.appendChild(svg);
    this.leaderSvg = svg;

    var keys = [0, 1, 2, 3, 4, 5, 6];
    for (var i = 0; i < keys.length; i++) {
      var k = keys[i];
      var line = document.createElementNS('http://www.w3.org/2000/svg', 'line');
      line.setAttribute('stroke', 'rgba(56, 189, 248, 0.55)');
      line.setAttribute('stroke-width', '1.5');
      svg.appendChild(line);
      this.leaderLines[k] = line;

      var el = document.createElement('div');
      el.style.position = 'absolute';
      el.style.transform = 'translate(-50%, -50%)';
      el.style.padding = '3px 7px';
      el.style.borderRadius = '6px';
      el.style.fontSize = '10px';
      el.style.fontFamily = 'monospace';
      el.style.fontWeight = '700';
      el.style.whiteSpace = 'nowrap';
      el.style.color = '#e2f1ff';
      el.style.background = 'rgba(8, 15, 28, 0.88)';
      el.style.border = '1px solid rgba(56, 189, 248, 0.55)';
      el.style.boxShadow = '0 2px 8px rgba(0,0,0,0.45)';
      el.style.transition = 'opacity 0.15s ease';
      el.style.cursor = 'pointer';
      (function (organIdx) {
        el.addEventListener('pointerdown', function (e) { e.stopPropagation(); });
        el.addEventListener('pointerup', function (e) { e.stopPropagation(); });
        el.addEventListener('click', function (e) {
          e.stopPropagation();
          var sp = self.organSpring[organIdx];
          if (sp) {
            sp.vz -= 0.09;
            sp.pulseAmp = 0.14;
          }
          self.focusOrgan(organIdx);
          if (typeof self.onOrganSelected === 'function') {
            self.onOrganSelected(organIdx);
          }
        });
      })(k);
      this.tagOverlay.appendChild(el);
      this.tagNodes[k] = el;
    }
  };

  OrganMapThreeInstance.prototype._dynamicOrganLabel = function (k) {
    if (k === 2) {
      var enz = String(this.state.enzyme || this.state.pathway || '').toLowerCase();
      var drug = String(this.state.drugName || '').toLowerCase();
      if (enz.indexOf('proteol') !== -1 || enz.indexOf('dpp') !== -1 || drug.indexOf('tirzepatide') !== -1 || drug.indexOf('semaglutide') !== -1) {
        return 'Liver (Glucagon / Steatosis)';
      }
      if (enz) return 'Liver (' + (this.state.enzyme || 'Hepatic') + ')';
    }
    return this.organNames[k];
  };

  OrganMapThreeInstance.prototype._updateProjectedTags = function () {
    if (!this.tagOverlay) return;
    this.tagOverlay.style.display = this.showTags ? 'block' : 'none';
    if (!this.showTags || !this.camera || !this.renderer) return;

    var w = this.container.clientWidth || 1;
    var h = this.container.clientHeight || 1;
    var occPct = Math.round((this.state.occupancy || 0.78) * 100);
    var egfr = Math.round(this.state.egfr || 95);

    var keys = [0, 1, 2, 3, 4, 5, 6];
    var visible = [];
    for (var i = 0; i < keys.length; i++) {
      var k = keys[i];
      var basePos = this.organBasePos[k] || (this.organMeshes[k] ? this.organMeshes[k].position : null);
      if (k === 5) basePos = new THREE.Vector3(-0.62, 0.72, 0.16); // Left lung anterior surface pin
      var el = this.tagNodes[k];
      var line = this.leaderLines ? this.leaderLines[k] : null;
      if (!basePos || !el) continue;

      // Project from static rest-pose anatomical landmark (eliminates respiratory jitter)
      var v = basePos.clone().project(this.camera);
      if (v.z > 1 || v.z < -1) {
        el.style.display = 'none';
        if (line) line.style.display = 'none';
        continue;
      }
      el.style.display = 'block';
      if (line) line.style.display = 'block';

      // Camera-hemisphere backface occlusion check: cos(theta) = n_organ . v_cam
      var normal = new THREE.Vector3(basePos.x, 0, basePos.z >= 0 ? Math.max(0.35, basePos.z) : basePos.z).normalize();
      if (k === 4) normal.set(0, 0, -1); // Kidneys are retroperitoneal (posterior)
      var toCam = this.camera.position.clone().sub(basePos).normalize();
      var cosTheta = normal.dot(toCam);
      var isBackface = cosTheta < -0.15;
      el.style.opacity = isBackface ? '0.18' : '1.0';
      el.style.pointerEvents = isBackface ? 'none' : 'auto';
      if (line) line.setAttribute('stroke-opacity', isBackface ? '0.15' : '0.65');

      var isActive = this.selectedOrgan === k || this.highlightedOrgans.indexOf(k) !== -1;
      el.style.borderColor = isActive ? '#00e676' : 'rgba(56, 189, 248, 0.45)';
      var metric = k === 4 ? ('eGFR ' + egfr) : ('Occ ' + occPct + '%');
      el.textContent = this._dynamicOrganLabel(k) + ' · ' + metric;

      var pinX = Math.max(20, Math.min(w - 20, (v.x * 0.5 + 0.5) * w));
      var pinY = Math.max(20, Math.min(h - 20, (-v.y * 0.5 + 0.5) * h));
      // Offset initial pill slightly outward from center
      var lx = Math.max(68, Math.min(w - 68, pinX + (pinX >= w * 0.5 ? 28 : -28)));
      var ly = Math.max(22, Math.min(h - 22, pinY - 18));
      visible.push({ k: k, el: el, line: line, pinX: pinX, pinY: pinY, x: lx, y: ly, hw: 74, hh: 14 });
    }

    // 2D Screen-Space 8-iteration bounding-box repulsion solver (minGap = 8px)
    var minGap = 8;
    for (var iter = 0; iter < 8; iter++) {
      for (var a = 0; a < visible.length; a++) {
        for (var b = a + 1; b < visible.length; b++) {
          var pa = visible[a], pb = visible[b];
          var dx = pb.x - pa.x;
          var dy = pb.y - pa.y;
          var overlapX = (pa.hw + pb.hw + minGap) - Math.abs(dx);
          var overlapY = (pa.hh + pb.hh + minGap) - Math.abs(dy);
          if (overlapX > 0 && overlapY > 0) {
            var pushY = (overlapY * 0.55) * (dy >= 0 ? 1 : -1);
            if (Math.abs(dy) < 1) pushY = (a % 2 === 0 ? -1 : 1) * (overlapY * 0.55);
            pa.y = Math.max(22, Math.min(h - 22, pa.y - pushY));
            pb.y = Math.max(22, Math.min(h - 22, pb.y + pushY));
          }
        }
      }
    }

    for (var m = 0; m < visible.length; m++) {
      var item = visible[m];
      item.el.style.left = item.x + 'px';
      item.el.style.top = item.y + 'px';
      if (item.line) {
        item.line.setAttribute('x1', String(item.pinX));
        item.line.setAttribute('y1', String(item.pinY));
        item.line.setAttribute('x2', String(item.x));
        item.line.setAttribute('y2', String(item.y));
      }
    }
  };

  OrganMapThreeInstance.prototype.applyRenderMode = function (mode) {
    this.renderMode = mode || 'photorealistic';
    var keys = Object.keys(this.organMaterials);
    for (var i = 0; i < keys.length; i++) {
      var k = Number(keys[i]);
      var mesh = this.organMeshes[k];
      if (mesh) mesh.visible = true;
      var mat = this.organMaterials[k];
      if (!mat) continue;

      if (this.renderMode === 'translucent') {
        mat.wireframe = false;
        mat.transparent = true;
        mat.opacity = 0.24;
        mat.depthWrite = false;
        mat.roughness = 0.16;
        mat.clearcoat = 0.95;
        mat.emissiveIntensity = 0.35;
      } else if (this.renderMode === 'schematic') {
        mat.wireframe = true;
        mat.transparent = true;
        mat.opacity = 0.68;
        mat.depthWrite = true;
        mat.emissiveIntensity = 0.28;
      } else {
        mat.wireframe = false;
        mat.transparent = false;
        mat.opacity = 1.0;
        mat.depthWrite = true;
        mat.roughness = 0.28;
        mat.clearcoat = 0.90;
        mat.emissiveIntensity = 0.15;
      }
      mat.needsUpdate = true;
    }
  };

  OrganMapThreeInstance.prototype.setCutawayDepth = function (depth) {
    this.cutawayDepth = Math.max(0, Math.min(1, Number(depth) || 0));
    if (this.clipPlane) {
      this.clipPlane.constant = 2.0 - this.cutawayDepth * 2.8;
    }
  };

  OrganMapThreeInstance.prototype.setShowTags = function (enabled) {
    this.showTags = !!enabled;
    this._updateProjectedTags();
  };

  OrganMapThreeInstance.prototype.focusOrgan = function (organIndex) {
    this.selectedOrgan = organIndex;
    this.focusedOrgan = organIndex;
    var base = this.organBasePos[organIndex];
    if (!base || !this.lookAtTarget) return;
    var angles = {
      0: { theta: 0.22, phi: 1.28, radius: 2.8 }, // Brain
      1: { theta: -0.25, phi: 1.44, radius: 2.9 }, // Stomach
      2: { theta: 0.38, phi: 1.42, radius: 2.9 }, // Liver
      3: { theta: 0.15, phi: 1.40, radius: 2.7 }, // Heart & Aorta
      4: { theta: 2.65, phi: 1.45, radius: 3.1 }, // Kidneys (posterior-lateral)
      5: { theta: -0.42, phi: 1.38, radius: 3.2 }, // Lungs
      6: { theta: 0.28, phi: 1.48, radius: 2.8 }  // Pancreas
    };
    var targetSpherical = angles[organIndex] || { theta: 0.14, phi: 1.44, radius: 3.0 };
    this._startCameraLerp(base.clone(), targetSpherical, 0.65);
  };

  OrganMapThreeInstance.prototype._startCameraLerp = function (toTarget, toSpherical, durationSec) {
    if (!this.lookAtTarget) return;
    this.cameraAnim = {
      startMs: performance.now(),
      durationMs: (durationSec || 0.65) * 1000,
      fromTarget: this.lookAtTarget.clone(),
      toTarget: toTarget,
      fromSpherical: {
        theta: this.spherical.theta,
        phi: this.spherical.phi,
        radius: this.spherical.radius
      },
      toSpherical: toSpherical
    };
  };

  OrganMapThreeInstance.prototype.zoomBy = function (factor) {
    this.cameraAnim = null;
    this.spherical.radius = Math.max(2.0, Math.min(16.0, this.spherical.radius * factor));
    this._syncCameraFromSpherical();
  };

  OrganMapThreeInstance.prototype.resetCamera = function () {
    this.focusedOrgan = null;
    this._startCameraLerp(
      new THREE.Vector3(0, 0.15, 0),
      { theta: 0.08, phi: 1.48, radius: 7.4 },
      0.65
    );
  };

  OrganMapThreeInstance.prototype.setCameraPreset = function (preset) {
    if (preset === 'brain') {
      this.focusOrgan(0);
    } else if (preset === 'thorax') {
      this.focusOrgan(3);
    } else if (preset === 'hepatic') {
      this.focusOrgan(2);
    } else if (preset === 'renal') {
      this.focusOrgan(4);
    } else {
      this.resetCamera();
    }
  };

  OrganMapThreeInstance.prototype.setTimeScale = function (speed) {
    this.timeScale = Math.max(0.1, Math.min(3.0, Number(speed) || 1.0));
  };

  OrganMapThreeInstance.prototype.setPaused = function (paused) {
    this.paused = !!paused;
  };

  OrganMapThreeInstance.prototype.setCyclePhase = function (phase) {
    var clamped = Math.max(0.0, Math.min(1.0, Number(phase) || 0.0));
    this.simTime = clamped * 4.0;
  };

  OrganMapThreeInstance.prototype.updateTwinState = function (payload) {
    if (!payload) return;
    for (var k in payload) {
      if (Object.prototype.hasOwnProperty.call(payload, k)) {
        this.state[k] = payload[k];
      }
    }
    if (Array.isArray(payload.highlightedOrgans)) {
      this.highlightedOrgans = payload.highlightedOrgans;
    }
    if (typeof payload.selectedOrgan === 'number' && payload.selectedOrgan !== this.selectedOrgan) {
      this.selectedOrgan = payload.selectedOrgan;
    }
  };

  OrganMapThreeInstance.prototype._startLoop = function () {
    var self = this;
    var clock = new THREE.Clock();

    function frame() {
      if (self.disposed) return;
      self._rafId = requestAnimationFrame(frame);
      var dt = Math.min(clock.getDelta(), 0.05);
      if (!self.paused) {
        self.simTime += dt * self.timeScale;
      }
      var t = self.simTime;

      if (self.cameraAnim && self.lookAtTarget) {
        var elapsed = performance.now() - self.cameraAnim.startMs;
        var rawP = Math.min(1.0, elapsed / self.cameraAnim.durationMs);
        var ease = 1.0 - Math.pow(1.0 - rawP, 3);
        var a = self.cameraAnim;
        self.spherical.theta = a.fromSpherical.theta + (a.toSpherical.theta - a.fromSpherical.theta) * ease;
        self.spherical.phi = a.fromSpherical.phi + (a.toSpherical.phi - a.fromSpherical.phi) * ease;
        self.spherical.radius = a.fromSpherical.radius + (a.toSpherical.radius - a.fromSpherical.radius) * ease;
        self.lookAtTarget.lerpVectors(a.fromTarget, a.toTarget, ease);
        self._syncCameraFromSpherical();
        if (rawP >= 1.0) {
          self.cameraAnim = null;
        }
      }

      var hrFreq = ((self.state.heartRate || 74) / 60.0) * Math.PI * 2;
      var rrFreq = ((self.state.respiratoryRate || 16) / 60.0) * Math.PI * 2;
      var heartPulse = 1.0 + 0.065 * Math.pow(Math.max(0, Math.sin(t * hrFreq)), 2);
      var lungBreath = 1.0 + 0.045 * Math.sin(t * rrFreq);

      if (self.organMeshes[3]) self.organMeshes[3].scale.setScalar(heartPulse);
      if (self.lungGroup) self.lungGroup.scale.set(lungBreath, 1.0 + (lungBreath - 1.0) * 0.6, lungBreath);
      if (self.organMeshes[0]) self.organMeshes[0].scale.setScalar(1.0 + 0.012 * Math.sin(t * hrFreq));
      if (self.organMeshes[4]) {
        var egfrScale = 0.98 + 0.03 * ((self.state.egfr || 95) / 120.0) * Math.sin(t * hrFreq - 0.6);
        self.organMeshes[4].scale.setScalar(egfrScale);
      }

      var springKeys = [0, 1, 2, 3, 4, 5, 6];
      for (var i = 0; i < springKeys.length; i++) {
        var ok = springKeys[i];
        var sp = self.organSpring[ok];
        var base = self.organBasePos[ok];
        var mesh = self.organMeshes[ok];
        if (!sp || !base || !mesh) continue;

        var az = -42.0 * sp.dz - 6.5 * sp.vz;
        sp.vz += az * dt;
        sp.dz += sp.vz * dt;
        sp.pulseAmp *= 0.92;

        var diaphOffset = (ok === 1 || ok === 2) ? -0.035 * Math.sin(t * rrFreq) : 0.0;
        mesh.position.set(base.x, base.y + diaphOffset, base.z + sp.dz);

        var mat = self.organMaterials[ok];
        if (mat) {
          var isTarget = self.selectedOrgan === ok || self.highlightedOrgans.indexOf(ok) !== -1;
          var baseCol = new THREE.Color(self.organBaseColors[ok]);
          if (self.focusedOrgan !== null && !isTarget) {
            baseCol.multiplyScalar(0.58);
          }
          if (self.state.toxicAlert && !self.state.antidoteActive && isTarget) {
            baseCol.lerp(new THREE.Color(0x4a2536), 0.55);
          }
          mat.color.copy(baseCol);
          mat.emissive.setHex(
            self.state.antidoteActive && isTarget
              ? 0x004d2a
              : (isTarget ? 0x003b4d : 0x000000)
          );
          mat.emissiveIntensity = isTarget ? (0.45 + 0.25 * Math.sin(t * 3.0)) : 0.0;
        }
      }

      if (self.pkPoints && self.particleSeeds) {
        var posAttr = self.pkPoints.geometry.getAttribute('position');
        var colAttr = self.pkPoints.geometry.getAttribute('color');
        var occ = Math.max(0.1, Math.min(1.0, self.state.occupancy || 0.78));
        var speedMult = (self.state.dose || 1.0) * (self.state.antidoteActive ? 1.8 : 1.0);
        for (var p = 0; p < self.particleSeeds.length; p++) {
          var seed = self.particleSeeds[p];
          var targetIdx = (self.focusedOrgan !== null && p % 10 < 7) ? self.focusedOrgan : seed.targetOrgan;
          var targetPos = self.organBasePos[targetIdx] || new THREE.Vector3(0, 0, 0);
          var ang = t * seed.speed * speedMult + seed.phase;
          var radius = 0.22 + (1.0 - occ) * 0.55;
          posAttr.setXYZ(
            p,
            targetPos.x + Math.cos(ang) * radius,
            targetPos.y + Math.sin(ang * 0.7) * radius * 0.8,
            targetPos.z + Math.sin(ang) * radius
          );
          if (self.state.antidoteActive) {
            colAttr.setXYZ(p, 0.0, 0.9, 0.46);
          } else if (self.state.toxicAlert) {
            colAttr.setXYZ(p, 1.0, 0.32, 0.32);
          } else {
            colAttr.setXYZ(p, 0.0, 0.9, 1.0);
          }
        }
        posAttr.needsUpdate = true;
        colAttr.needsUpdate = true;
      }

      self._updateProjectedTags();
      self.renderer.render(self.scene, self.camera);
    }
    this._rafId = requestAnimationFrame(frame);
  };

  OrganMapThreeInstance.prototype.handleResize = function () {
    if (this.disposed || !this.container || !this.renderer || !this.camera) return;
    var w = this.container.clientWidth;
    var h = this.container.clientHeight;
    if (w < 10 || h < 10) return;
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    this.renderer.setSize(w, h, false);
    this.renderer.render(this.scene, this.camera);
  };

  OrganMapThreeInstance.prototype.dispose = function () {
    this.disposed = true;
    if (this._rafId) cancelAnimationFrame(this._rafId);
    if (this.resizeObserver) this.resizeObserver.disconnect();
    if (this.textures) {
      if (this.textures.albedo) this.textures.albedo.dispose();
      if (this.textures.normal) this.textures.normal.dispose();
      if (this.textures.roughness) this.textures.roughness.dispose();
    }
    if (this.renderer) this.renderer.dispose();
    delete _instances[this.containerId];
  };

  global.initOrganMapThreeViewer = function (containerId, options) {
    if (_instances[containerId]) {
      _instances[containerId].dispose();
    }
    var inst = new OrganMapThreeInstance(containerId, options);
    _instances[containerId] = inst;
    return inst;
  };

  global.getOrganMapThreeInstance = function (containerId) {
    return _instances[containerId] || null;
  };
})(window);
