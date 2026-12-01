/**
 * Quantum Forge — Multi-Organ 3D WebGL Physics Twin Engine (organ_map_three_engine.js)
 * Procedural Wet-Tissue PBR shaders, Mass-Spring-Damper viscoelastic recoil,
 * 120-frame physiological kinematics, PK biodistribution particles, and 3D leader-line tags.
 * Educational Simulation Only — 7-Pillar SaMD Legal Shield.
 */
(function (global) {
  'use strict';

  var _instances = {};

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

    // Base parenchyma gradient + organic capillary striations
    actx.fillStyle = '#d48d8d';
    actx.fillRect(0, 0, size, size);
    rctx.fillStyle = '#383838';
    rctx.fillRect(0, 0, size, size);
    nctx.fillStyle = 'rgb(128,128,255)';
    nctx.fillRect(0, 0, size, size);

    for (var i = 0; i < 240; i++) {
      var x = (Math.sin(i * 12.9898) * 0.5 + 0.5) * size;
      var y = (Math.cos(i * 78.233) * 0.5 + 0.5) * size;
      var r = 8 + (i % 18);
      actx.fillStyle = i % 2 === 0 ? 'rgba(180, 75, 82, 0.10)' : 'rgba(245, 195, 195, 0.08)';
      actx.beginPath();
      actx.arc(x, y, r, 0, Math.PI * 2);
      actx.fill();

      rctx.fillStyle = i % 3 === 0 ? 'rgba(30,30,30,0.18)' : 'rgba(95,95,95,0.12)';
      rctx.beginPath();
      rctx.arc(x, y, r * 0.8, 0, Math.PI * 2);
      rctx.fill();

      nctx.strokeStyle = i % 2 === 0 ? 'rgba(155,140,255,0.22)' : 'rgba(105,115,255,0.22)';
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

    // Live Physiological & PK Twin state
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
      0: 0xd89a9e, // Brain
      1: 0xd98a7c, // Stomach / GI
      2: 0x6e231e, // Liver
      3: 0x8e1c24, // Heart & Vascular
      4: 0x7c2326, // Kidneys
      5: 0xe48d96  // Lungs (thoracic respiratory)
    };
    this.organNames = {
      0: 'Brain & CNS',
      1: 'Stomach & Pancreas',
      2: 'Liver (CYP450)',
      3: 'Heart & Aorta',
      4: 'Kidneys (eGFR)'
    };

    this._initScene();
  }

  OrganMapThreeInstance.prototype._initScene = function () {
    if (!this.container || typeof THREE === 'undefined') return;
    var self = this;
    var w = Math.max(this.container.clientWidth || 360, 200);
    var h = Math.max(this.container.clientHeight || 340, 200);

    this.scene = new THREE.Scene();
    this.scene.background = new THREE.Color(0x060b16);

    this.camera = new THREE.PerspectiveCamera(42, w / h, 0.1, 60);
    this.camera.position.set(0.2, 0.6, 8.2);
    this.targetCameraPos = null;
    this.targetLookAt = new THREE.Vector3(0, 0.1, 0);

    this.renderer = new THREE.WebGLRenderer({ antialias: true, alpha: false, powerPreference: 'high-performance' });
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2.0));
    this.renderer.setSize(w, h);
    this.renderer.localClippingEnabled = true;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.15;

    this.container.innerHTML = '';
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

    // Context-loss recovery
    this.renderer.domElement.addEventListener('webglcontextlost', function (e) {
      e.preventDefault();
    });
    this.renderer.domElement.addEventListener('webglcontextrestored', function () {
      self.handleResize();
    });

    // Controls
    if (typeof THREE.OrbitControls === 'function') {
      this.controls = new THREE.OrbitControls(this.camera, this.renderer.domElement);
      this.controls.enableDamping = true;
      this.controls.dampingFactor = 0.08;
      this.controls.minDistance = 2.2;
      this.controls.maxDistance = 16.0;
      this.controls.target.copy(this.targetLookAt);
    }

    // Three-point studio lighting
    this.scene.add(new THREE.HemisphereLight(0xcfe8ff, 0x1b1020, 0.85));
    var key = new THREE.DirectionalLight(0xfff5ec, 1.35);
    key.position.set(4, 6, 6);
    this.scene.add(key);
    var rim = new THREE.DirectionalLight(0x00e5ff, 0.75);
    rim.position.set(-5, 3, -4);
    this.scene.add(rim);
    var fill = new THREE.PointLight(0xff7788, 0.65, 18);
    fill.position.set(0, -3, 4);
    this.scene.add(fill);

    this.clipPlane = new THREE.Plane(new THREE.Vector3(0, 0, -1), 10.0);
    this.textures = createProceduralTissueTextures();
    this._buildAnatomicalTwin();
    this._buildPkParticles();
    this._bindPointerInteractions();

    // ResizeObserver
    if (window.ResizeObserver) {
      this.resizeObserver = new ResizeObserver(function () {
        self.handleResize();
      });
      this.resizeObserver.observe(this.container);
    }

    this.applyRenderMode(this.renderMode);
    this._startLoop();
  };

  OrganMapThreeInstance.prototype._makeOrganMaterial = function (organKey, hexColor) {
    var mat = new THREE.MeshPhysicalMaterial({
      color: hexColor,
      map: this.textures.albedo,
      normalMap: this.textures.normal,
      roughnessMap: this.textures.roughness,
      roughness: 0.32,
      metalness: 0.04,
      clearcoat: 0.90,
      clearcoatRoughness: 0.14,
      sheen: 0.35,
      sheenColor: new THREE.Color(0xff9aa2),
      clippingPlanes: [this.clipPlane],
      clipShadows: true,
      side: THREE.DoubleSide
    });
    this.organMaterials[organKey] = mat;
    return mat;
  };

  OrganMapThreeInstance.prototype._registerOrgan = function (key, mesh, pos) {
    mesh.userData.organIndex = key;
    mesh.position.copy(pos);
    this.scene.add(mesh);
    this.organMeshes[key] = mesh;
    this.organBasePos[key] = pos.clone();
    this.organSpring[key] = { dx: 0, dy: 0, dz: 0, vx: 0, vy: 0, vz: 0, pulseAmp: 0 };
  };

  OrganMapThreeInstance.prototype._buildAnatomicalTwin = function () {
    // Ghost Torso / Ribcage Reference Silhouette
    var torsoGeo = new THREE.CylinderGeometry(1.38, 1.15, 4.3, 28, 1, true);
    var torsoMat = new THREE.MeshBasicMaterial({
      color: 0x38bdf8,
      wireframe: true,
      transparent: true,
      opacity: 0.08
    });
    var torso = new THREE.Mesh(torsoGeo, torsoMat);
    torso.position.set(0, -0.1, 0);
    this.scene.add(torso);
    this.torsoMesh = torso;

    // 0: Brain (gyral hemisphere pair)
    var brainGroup = new THREE.Group();
    var brainMat = this._makeOrganMaterial(0, this.organBaseColors[0]);
    var hemiGeo = new THREE.SphereGeometry(0.52, 28, 22);
    hemiGeo.scale(0.85, 0.92, 1.18);
    var leftHemi = new THREE.Mesh(hemiGeo, brainMat);
    leftHemi.position.set(-0.24, 0, 0);
    leftHemi.userData.organIndex = 0;
    var rightHemi = new THREE.Mesh(hemiGeo, brainMat);
    rightHemi.position.set(0.24, 0, 0);
    rightHemi.userData.organIndex = 0;
    brainGroup.add(leftHemi, rightHemi);
    this._registerOrgan(0, brainGroup, new THREE.Vector3(0, 2.35, 0));

    // 5: Lungs (flanking thoracic pair)
    var lungMat = this._makeOrganMaterial(5, this.organBaseColors[5]);
    var lungGroup = new THREE.Group();
    var lungGeo = new THREE.SphereGeometry(0.58, 24, 20);
    lungGeo.scale(0.75, 1.38, 0.85);
    var leftLung = new THREE.Mesh(lungGeo, lungMat);
    leftLung.position.set(-0.62, 0, -0.05);
    var rightLung = new THREE.Mesh(lungGeo, lungMat);
    rightLung.position.set(0.62, 0, -0.05);
    lungGroup.add(leftLung, rightLung);
    lungGroup.position.set(0, 0.88, -0.05);
    this.scene.add(lungGroup);
    this.lungGroup = lungGroup;

    // 3: Heart & Aortic Arch
    var heartGroup = new THREE.Group();
    var heartMat = this._makeOrganMaterial(3, this.organBaseColors[3]);
    var heartGeo = new THREE.SphereGeometry(0.36, 24, 20);
    heartGeo.scale(0.88, 1.15, 0.86);
    var heartCore = new THREE.Mesh(heartGeo, heartMat);
    heartCore.rotation.z = 0.28;
    heartCore.userData.organIndex = 3;
    var aortaCurve = new THREE.CatmullRomCurve3([
      new THREE.Vector3(0, 0.2, 0),
      new THREE.Vector3(0.08, 0.62, 0.05),
      new THREE.Vector3(-0.08, 0.55, -0.18),
      new THREE.Vector3(-0.05, -2.1, -0.22)
    ]);
    var aortaMesh = new THREE.Mesh(new THREE.TubeGeometry(aortaCurve, 28, 0.065, 10, false), heartMat);
    aortaMesh.userData.organIndex = 3;
    heartGroup.add(heartCore, aortaMesh);
    this._registerOrgan(3, heartGroup, new THREE.Vector3(0.14, 0.72, 0.28));

    // 2: Liver (right-upper-quadrant wedge)
    var liverMat = this._makeOrganMaterial(2, this.organBaseColors[2]);
    var liverGeo = new THREE.SphereGeometry(0.56, 26, 20);
    liverGeo.scale(1.25, 0.68, 0.85);
    var liverMesh = new THREE.Mesh(liverGeo, liverMat);
    liverMesh.rotation.z = -0.18;
    this._registerOrgan(2, liverMesh, new THREE.Vector3(-0.48, -0.06, 0.22));

    // 1: Stomach & Pancreas (J-curve + retroperitoneal pancreas)
    var giGroup = new THREE.Group();
    var giMat = this._makeOrganMaterial(1, this.organBaseColors[1]);
    var stomCurve = new THREE.CatmullRomCurve3([
      new THREE.Vector3(-0.18, 0.35, 0.05),
      new THREE.Vector3(0.28, 0.10, 0.14),
      new THREE.Vector3(0.12, -0.28, 0.10),
      new THREE.Vector3(-0.22, -0.24, 0.02)
    ]);
    var stomMesh = new THREE.Mesh(new THREE.TubeGeometry(stomCurve, 24, 0.20, 14, false), giMat);
    stomMesh.userData.organIndex = 1;
    var pancMesh = new THREE.Mesh(new THREE.CapsuleGeometry(0.10, 0.48, 8, 12), giMat);
    pancMesh.rotation.z = 1.42;
    pancMesh.position.set(0.05, -0.18, -0.10);
    pancMesh.userData.organIndex = 1;
    giGroup.add(stomMesh, pancMesh);
    this._registerOrgan(1, giGroup, new THREE.Vector3(0.36, -0.22, 0.22));

    // 4: Bilateral Kidneys + Ureters
    var kidneyGroup = new THREE.Group();
    var kidneyMat = this._makeOrganMaterial(4, this.organBaseColors[4]);
    var kGeo = new THREE.SphereGeometry(0.24, 20, 16);
    kGeo.scale(0.75, 1.30, 0.68);
    var lk = new THREE.Mesh(kGeo, kidneyMat);
    lk.position.set(-0.55, 0.06, 0);
    lk.rotation.z = -0.15;
    lk.userData.organIndex = 4;
    var rk = new THREE.Mesh(kGeo, kidneyMat);
    rk.position.set(0.55, -0.04, 0);
    rk.rotation.z = 0.15;
    rk.userData.organIndex = 4;
    kidneyGroup.add(lk, rk);
    this._registerOrgan(4, kidneyGroup, new THREE.Vector3(0, -0.95, -0.25));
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
      opacity: 0.88,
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

    dom.addEventListener('pointerdown', function (e) {
      downPos = { x: e.clientX, y: e.clientY };
    });

    dom.addEventListener('pointerup', function (e) {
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
          // Apply soft-body impulse recoil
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

    dom.addEventListener('dblclick', function () {
      self.resetCamera();
    });
  };

  OrganMapThreeInstance.prototype._createTagElements = function () {
    this.tagNodes = {};
    var keys = [0, 1, 2, 3, 4];
    for (var i = 0; i < keys.length; i++) {
      var k = keys[i];
      var el = document.createElement('div');
      el.style.position = 'absolute';
      el.style.transform = 'translate(-50%, -100%)';
      el.style.padding = '3px 7px';
      el.style.borderRadius = '6px';
      el.style.fontSize = '10px';
      el.style.fontFamily = 'monospace';
      el.style.fontWeight = '700';
      el.style.whiteSpace = 'nowrap';
      el.style.color = '#e2f1ff';
      el.style.background = 'rgba(8, 15, 28, 0.84)';
      el.style.border = '1px solid rgba(56, 189, 248, 0.55)';
      el.style.boxShadow = '0 2px 8px rgba(0,0,0,0.45)';
      this.tagOverlay.appendChild(el);
      this.tagNodes[k] = el;
    }
  };

  OrganMapThreeInstance.prototype._updateProjectedTags = function () {
    if (!this.tagOverlay) return;
    this.tagOverlay.style.display = this.showTags ? 'block' : 'none';
    if (!this.showTags || !this.camera || !this.renderer) return;

    var w = this.container.clientWidth || 1;
    var h = this.container.clientHeight || 1;
    var occPct = Math.round((this.state.occupancy || 0.78) * 100);
    var egfr = Math.round(this.state.egfr || 95);

    var keys = [0, 1, 2, 3, 4];
    for (var i = 0; i < keys.length; i++) {
      var k = keys[i];
      var mesh = this.organMeshes[k];
      var el = this.tagNodes[k];
      if (!mesh || !el) continue;

      var v = mesh.position.clone().project(this.camera);
      if (v.z > 1 || v.z < -1) {
        el.style.display = 'none';
        continue;
      }
      el.style.display = 'block';
      var sx = (v.x * 0.5 + 0.5) * w;
      var sy = (-v.y * 0.5 + 0.5) * h;
      el.style.left = Math.max(48, Math.min(w - 48, sx)) + 'px';
      el.style.top = Math.max(24, Math.min(h - 10, sy - 16)) + 'px';

      var isActive = this.selectedOrgan === k || this.highlightedOrgans.indexOf(k) !== -1;
      el.style.borderColor = isActive ? '#00e676' : 'rgba(56, 189, 248, 0.45)';
      var metric = k === 4 ? ('eGFR ' + egfr) : ('Occ ' + occPct + '%');
      el.textContent = this.organNames[k] + ' · ' + metric;
    }
  };

  OrganMapThreeInstance.prototype.applyRenderMode = function (mode) {
    this.renderMode = mode || 'photorealistic';
    var keys = Object.keys(this.organMaterials);
    for (var i = 0; i < keys.length; i++) {
      var k = Number(keys[i]);
      var mat = this.organMaterials[k];
      if (!mat) continue;

      if (this.renderMode === 'translucent') {
        mat.wireframe = false;
        mat.transparent = true;
        mat.opacity = 0.36;
        mat.transmission = 0.78;
        mat.ior = 1.36;
        mat.clearcoat = 0.95;
      } else if (this.renderMode === 'schematic') {
        mat.wireframe = true;
        mat.transparent = true;
        mat.opacity = 0.85;
        mat.transmission = 0.0;
      } else {
        mat.wireframe = false;
        mat.transparent = false;
        mat.opacity = 1.0;
        mat.transmission = 0.0;
        mat.clearcoat = 0.90;
      }
      mat.needsUpdate = true;
    }
  };

  OrganMapThreeInstance.prototype.setCutawayDepth = function (depth) {
    this.cutawayDepth = Math.max(0, Math.min(1, Number(depth) || 0));
    if (this.clipPlane) {
      // Sweeps coronal plane from z=+2.0 (unclipped) to z=-0.8 (deep cutaway)
      this.clipPlane.constant = 2.0 - this.cutawayDepth * 2.8;
    }
  };

  OrganMapThreeInstance.prototype.setShowTags = function (enabled) {
    this.showTags = !!enabled;
    this._updateProjectedTags();
  };

  OrganMapThreeInstance.prototype.focusOrgan = function (organIndex) {
    this.selectedOrgan = organIndex;
    var base = this.organBasePos[organIndex];
    if (!base) return;
    this.targetLookAt = base.clone();
    this.targetCameraPos = new THREE.Vector3(base.x * 0.4, base.y + 0.25, 4.2);
  };

  OrganMapThreeInstance.prototype.zoomBy = function (factor) {
    if (!this.camera || !this.controls) return;
    var dir = this.camera.position.clone().sub(this.controls.target);
    var nextLen = Math.max(2.2, Math.min(16.0, dir.length() * factor));
    dir.setLength(nextLen);
    this.camera.position.copy(this.controls.target).add(dir);
    this.controls.update();
  };

  OrganMapThreeInstance.prototype.resetCamera = function () {
    this.targetLookAt = new THREE.Vector3(0, 0.1, 0);
    this.targetCameraPos = new THREE.Vector3(0.2, 0.6, 8.2);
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
      var t = clock.elapsedTime;

      // Smooth camera LERP
      if (self.targetCameraPos && self.controls) {
        self.camera.position.lerp(self.targetCameraPos, 0.09);
        self.controls.target.lerp(self.targetLookAt, 0.09);
        if (self.camera.position.distanceTo(self.targetCameraPos) < 0.04) {
          self.targetCameraPos = null;
        }
      }
      if (self.controls) self.controls.update();

      // 120-frame physiological kinematics
      var hrFreq = ((self.state.heartRate || 74) / 60.0) * Math.PI * 2;
      var rrFreq = ((self.state.respiratoryRate || 16) / 60.0) * Math.PI * 2;
      var heartPulse = 1.0 + 0.065 * Math.pow(Math.max(0, Math.sin(t * hrFreq)), 2);
      var lungBreath = 1.0 + 0.045 * Math.sin(t * rrFreq);

      if (self.organMeshes[3]) {
        self.organMeshes[3].scale.setScalar(heartPulse);
      }
      if (self.lungGroup) {
        self.lungGroup.scale.set(lungBreath, 1.0 + (lungBreath - 1.0) * 0.6, lungBreath);
      }
      if (self.organMeshes[0]) {
        self.organMeshes[0].scale.setScalar(1.0 + 0.012 * Math.sin(t * hrFreq));
      }
      if (self.organMeshes[4]) {
        var egfrScale = 0.98 + 0.03 * ((self.state.egfr || 95) / 120.0) * Math.sin(t * hrFreq - 0.6);
        self.organMeshes[4].scale.setScalar(egfrScale);
      }

      // Mass-spring-damper tissue recoil + diaphragmatic coupling
      var springKeys = [0, 1, 2, 3, 4];
      for (var i = 0; i < springKeys.length; i++) {
        var ok = springKeys[i];
        var sp = self.organSpring[ok];
        var base = self.organBasePos[ok];
        var mesh = self.organMeshes[ok];
        if (!sp || !base || !mesh) continue;

        var kStiff = 42.0;
        var cDamp = 6.5;
        var az = -kStiff * sp.dz - cDamp * sp.vz;
        sp.vz += az * dt;
        sp.dz += sp.vz * dt;
        sp.pulseAmp *= 0.92;

        var diaphOffset = (ok === 1 || ok === 2) ? -0.035 * Math.sin(t * rrFreq) : 0.0;
        mesh.position.set(base.x, base.y + diaphOffset, base.z + sp.dz);

        // Pathology / toxicity tinting & emissive target highlighting
        var mat = self.organMaterials[ok];
        if (mat) {
          var isTarget = self.selectedOrgan === ok || self.highlightedOrgans.indexOf(ok) !== -1;
          var baseCol = new THREE.Color(self.organBaseColors[ok]);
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

      // Animate PK biodistribution particles
      if (self.pkPoints && self.particleSeeds) {
        var posAttr = self.pkPoints.geometry.getAttribute('position');
        var colAttr = self.pkPoints.geometry.getAttribute('color');
        var occ = Math.max(0.1, Math.min(1.0, self.state.occupancy || 0.78));
        var speedMult = (self.state.dose || 1.0) * (self.state.antidoteActive ? 1.8 : 1.0);
        for (var p = 0; p < self.particleSeeds.length; p++) {
          var seed = self.particleSeeds[p];
          var targetPos = self.organBasePos[seed.targetOrgan] || new THREE.Vector3(0, 0, 0);
          var ang = t * seed.speed * speedMult + seed.phase;
          var radius = 0.22 + (1.0 - occ) * 0.55;
          var px = targetPos.x + Math.cos(ang) * radius;
          var py = targetPos.y + Math.sin(ang * 0.7) * radius * 0.8;
          var pz = targetPos.z + Math.sin(ang) * radius;
          posAttr.setXYZ(p, px, py, pz);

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
    this.renderer.setSize(w, h);
  };

  OrganMapThreeInstance.prototype.dispose = function () {
    this.disposed = true;
    if (this._rafId) cancelAnimationFrame(this._rafId);
    if (this.resizeObserver) this.resizeObserver.disconnect();
    if (this.controls) this.controls.dispose();
    if (this.textures) {
      if (this.textures.albedo) this.textures.albedo.dispose();
      if (this.textures.normal) this.textures.normal.dispose();
      if (this.textures.roughness) this.textures.roughness.dispose();
    }
    if (this.renderer) {
      this.renderer.dispose();
    }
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
