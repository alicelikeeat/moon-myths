// 网页版 3D 动画用到的 three.js 部件。只打包这些，体积约为完整版的三分之一。
// 重新生成：sh tools/web/build_three.sh
export {
  WebGLRenderer, Scene, PerspectiveCamera, Group, Mesh, Sprite, Points, Line, LineLoop, Object3D,
  SphereGeometry, TorusGeometry, CylinderGeometry, ConeGeometry, BoxGeometry, PlaneGeometry, CircleGeometry,
  ExtrudeGeometry, ShapeGeometry, BufferGeometry, BufferAttribute, Float32BufferAttribute, Shape,
  MeshPhysicalMaterial, MeshStandardMaterial, MeshBasicMaterial, SpriteMaterial, PointsMaterial,
  LineBasicMaterial, LineDashedMaterial, ShadowMaterial,
  AmbientLight, HemisphereLight, DirectionalLight, PointLight,
  CanvasTexture, Color, Vector3, Vector2, MathUtils, PMREMGenerator, BackSide, DoubleSide,
  AdditiveBlending, NormalBlending, SRGBColorSpace, ACESFilmicToneMapping, PCFSoftShadowMap,
} from 'three'
