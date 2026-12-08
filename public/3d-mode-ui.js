/**
 * 3D Mode UI - 3D visualization, measurement, and model rendering
 * Renders 3D analysis results with wireframe, dimensions, and mesh info
 */

function render3DModeUI(activeItem, fallbackResult) {
  // Update standard fields
  if (activeItem.objectName) {
    els.resObjectName.textContent = activeItem.objectName;
  }
  
  // Update summary with shape info
  if (activeItem.shape3d) {
    const shapeIcons = {
      'box': '📦',
      'cylinder': '🥫',
      'sphere': '🔮',
      'pyramid': '🔺',
      'irregular': '🧩',
      'complex': '🎨'
    };
    const icon = shapeIcons[activeItem.shape3d] || '🎲';
    els.resSummary.textContent = `${icon} ${activeItem.shape3d.toUpperCase()} • ${activeItem.edges || 0} cạnh • Độ chắc chắn: ${activeItem.confidence3d || 0}%`;
  }

  // Dimensions section
  if (activeItem.estimatedDimensions) {
    if (els.formulasBlock) {
      els.formulasBlock.classList.remove('hidden');
      els.formulasBlock.querySelector('h4').textContent = '📏 Kích thước ước tính';
      els.resFormulas.innerHTML = '';
      
      const dims = activeItem.estimatedDimensions;
      const dimText = `${dims.length || '?'} × ${dims.width || '?'} × ${dims.height || '?'}`;
      
      const span = document.createElement('span');
      span.className = 'formula-chip';
      span.style.cssText = 'background: #E3F2FD; color: #1565C0; padding: 8px 12px; border-radius: 4px; font-weight: bold;';
      span.textContent = dimText;
      els.resFormulas.appendChild(span);
      
      // Volume & Surface Area
      if (activeItem.volume || activeItem.surfaceArea) {
        const vol = document.createElement('span');
        vol.className = 'formula-chip';
        vol.style.cssText = 'background: #F3E5F5; color: #6A1B9A; padding: 8px 12px; border-radius: 4px;';
        vol.textContent = `${activeItem.volume || ''} ${activeItem.surfaceArea ? ' • ' + activeItem.surfaceArea : ''}`.trim();
        els.resFormulas.appendChild(vol);
      }
    }
  }

  // Mesh & Vertices info
  if (activeItem.meshPoints || activeItem.meshFaces) {
    if (els.suggestedDishesBlock) {
      els.suggestedDishesBlock.classList.remove('hidden');
      els.suggestedDishesBlock.querySelector('h4').textContent = '🔗 Mesh & Hình học';
      els.resSuggestedDishes.innerHTML = '';
      
      const meshInfo = [
        `Điểm mesh: ${activeItem.meshPoints || 0}`,
        `Mặt: ${activeItem.meshFaces || 0}`,
        `Đỉnh: ${activeItem.vertices || 0}`,
        `Cạnh: ${activeItem.edges || 0}`
      ];
      
      meshInfo.forEach(info => {
        const li = document.createElement('li');
        li.textContent = info;
        els.resSuggestedDishes.appendChild(li);
      });
    }
  }

  // Material & Color
  if (els.stepsBlock) {
    els.stepsBlock.classList.remove('hidden');
    els.stepsBlock.querySelector('h4').textContent = '🎨 Vật liệu & Màu sắc';
    els.resStepsList.innerHTML = '';
    
    const matStep = document.createElement('li');
    matStep.className = 'solution-step-item';
    const matTitle = document.createElement('div');
    matTitle.className = 'solution-step-title';
    matTitle.textContent = `Vật liệu: ${activeItem.materials || 'Không xác định'}`;
    const matDetail = document.createElement('div');
    matDetail.className = 'solution-step-detail';
    matDetail.textContent = `Độ bóng: ${activeItem.textureDensity || '?'} • Màu: ${activeItem.color || '?'}`;
    matStep.appendChild(matTitle);
    matStep.appendChild(matDetail);
    els.resStepsList.appendChild(matStep);
  }

  // Confidence & Model Quality
  if (activeItem.confidence3d) {
    const confDiv = document.createElement('div');
    confDiv.style.cssText = 'background: #E8F5E9; padding: 12px; border-radius: 8px; border-left: 4px solid #4CAF50; margin-bottom: 16px;';
    
    const confBar = document.createElement('div');
    confBar.style.cssText = `
      background: #ddd;
      border-radius: 4px;
      height: 8px;
      margin-top: 8px;
      overflow: hidden;
    `;
    
    const confFill = document.createElement('div');
    confFill.style.cssText = `
      background: #4CAF50;
      height: 100%;
      width: ${activeItem.confidence3d}%;
      transition: width 0.3s;
    `;
    confBar.appendChild(confFill);
    
    confDiv.innerHTML = `<strong style="color: #2E7D32;">✓ Độ chắc chắn mô hình 3D: ${activeItem.confidence3d}%</strong>`;
    confDiv.appendChild(confBar);
    els.resultContent.appendChild(confDiv);
  }

  // 3D Visualization placeholder
  const vizDiv = document.createElement('div');
  vizDiv.className = 'info-block';
  vizDiv.style.cssText = 'background: #263238; color: white; padding: 16px; border-radius: 8px; margin-bottom: 16px; min-height: 300px; display: flex; align-items: center; justify-content: center;';
  
  const vizContent = document.createElement('div');
  vizContent.style.cssText = 'text-align: center;';
  vizContent.innerHTML = `
    <div style="font-size: 48px; margin-bottom: 12px;">🎲</div>
    <strong>Mô hình 3D</strong><br>
    <span style="font-size: 12px; color: #aaa;">
      ${activeItem.shape3d ? activeItem.shape3d.toUpperCase() : 'UNKNOWN'}<br>
      ${activeItem.meshPoints ? `${activeItem.meshPoints} points` : 'Loading...'}
    </span>
  `;
  vizDiv.appendChild(vizContent);
  
  // Placeholder for Three.js rendering
  vizDiv.id = '3d-canvas-placeholder';
  els.resultContent.appendChild(vizDiv);

  // Safety notes
  if (activeItem.safetyNotes && els.safetyBlock) {
    els.safetyBlock.classList.remove('hidden');
    els.resSafety.textContent = `⚠️ ${activeItem.safetyNotes}`;
  }

  // 3D-specific tip
  if (els.tipBlock) {
    els.tipBlock.classList.remove('hidden');
    els.tipBlock.className = 'alert alert-info';
    els.resTip.textContent = 'Ghi chú: Kích thước là ước tính dựa trên hình ảnh. Để đo chính xác, hãy sử dụng thước hoặc công cụ đo lường thực tế.';
  }
}

// Export for use
if (typeof module !== 'undefined' && module.exports) {
  module.exports = { render3DModeUI };
}
