/**
 * Health Mode UI - Medical diagnosis, treatment suggestions, and emergency warnings
 * Renders health analysis results with severity levels, medications, and safety notes
 */

function renderHealthResult(data) {
  if (!data) return '';

  const {
    objectName = 'Unknown',
    category = 'General',
    severityLevel = 'unknown',
    possibleDiseases = [],
    mainDiagnosis = 'Unknown',
    symptoms = [],
    causes = [],
    suggestedMedications = [],
    homeRemedies = [],
    emergencyWarning = false,
    emergencyReason = '',
    whenToSeeDoctor = [],
    prevention = [],
    diet = [],
    lifestyle = [],
    relatedTests = [],
    shortUse = '',
    howToUse = '',
    proInsights = '',
    safetyNotes = '',
  } = data;

  // Severity color coding
  const severityColors = {
    mild: '#4CAF50',
    moderate: '#FF9800',
    severe: '#FF5722',
    emergency: '#F44336',
    unknown: '#9E9E9E',
  };

  const severityLabels = {
    mild: '🟢 Nhẹ',
    moderate: '🟡 Trung bình',
    severe: '🟠 Nặng',
    emergency: '🔴 KHẨN CẤP',
    unknown: '⚫ Không xác định',
  };

  const bgColor = severityColors[severityLevel] || severityColors.unknown;
  const label = severityLabels[severityLevel] || severityLabels.unknown;

  // Emergency warning banner
  let emergencyBanner = '';
  if (emergencyWarning) {
    emergencyBanner = `
      <div style="background: #F44336; color: white; padding: 16px; border-radius: 8px; margin-bottom: 16px; border-left: 4px solid #C62828;">
        <strong style="font-size: 18px;">🚨 CẢNH BÁO KHẨN CẤP 🚨</strong>
        <p style="margin: 8px 0 0 0; font-size: 16px;">${escapeHtml(emergencyReason || 'Cần can thiệp y tế ngay lập tức!')}</p>
        <p style="margin: 8px 0 0 0; font-weight: bold;">GỌI CẤP CỨU: 115</p>
      </div>
    `;
  }

  // Build HTML
  return `
    <div style="font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; padding: 16px;">
      ${emergencyBanner}
      
      <!-- Header -->
      <div style="background: ${bgColor}; color: white; padding: 16px; border-radius: 8px; margin-bottom: 16px;">
        <div style="font-size: 24px; margin-bottom: 8px;">🏥 ${escapeHtml(mainDiagnosis)}</div>
        <div style="font-size: 14px; opacity: 0.9;">Mức độ: ${label} | Chuyên khoa: ${escapeHtml(category)}</div>
      </div>

      <!-- Main diagnosis info -->
      <div style="background: #f5f5f5; padding: 12px; border-radius: 8px; margin-bottom: 16px; border-left: 4px solid ${bgColor};">
        <strong>Triệu chứng quan sát:</strong><br>
        <div style="margin-top: 8px; line-height: 1.6;">
          ${symptoms.map(s => `<span style="display: inline-block; background: white; padding: 4px 8px; margin: 4px; border-radius: 4px; border-left: 2px solid ${bgColor};">📌 ${escapeHtml(s)}</span>`).join('')}
        </div>
      </div>

      <!-- Possible diseases -->
      <div style="background: white; padding: 12px; border-radius: 8px; margin-bottom: 16px; border: 1px solid #e0e0e0;">
        <strong style="color: ${bgColor};">🔍 Các chẩn đoán khả năng:</strong>
        <div style="margin-top: 8px; line-height: 1.8;">
          ${possibleDiseases.map(d => `<div style="padding: 6px; border-left: 2px solid ${bgColor};">📊 ${escapeHtml(d)}</div>`).join('')}
        </div>
      </div>

      <!-- Causes -->
      <div style="background: white; padding: 12px; border-radius: 8px; margin-bottom: 16px; border: 1px solid #e0e0e0;">
        <strong style="color: ${bgColor};">🔗 Nguyên nhân:</strong>
        <ul style="margin: 8px 0; padding-left: 20px;">
          ${causes.map(c => `<li>${escapeHtml(c)}</li>`).join('')}
        </ul>
      </div>

      <!-- Medications -->
      <div style="background: #E3F2FD; padding: 12px; border-radius: 8px; margin-bottom: 16px; border-left: 4px solid #2196F3;">
        <strong style="color: #1565C0;">💊 Thuốc gợi ý:</strong>
        <div style="margin-top: 8px; line-height: 1.8;">
          ${suggestedMedications.map(m => `<div style="padding: 6px; background: white; border-radius: 4px; margin-bottom: 4px;">🔹 ${escapeHtml(m)}</div>`).join('')}
        </div>
        <p style="margin-top: 8px; font-size: 12px; color: #1565C0;">⚠️ <strong>THAM KHỬ: Liều lượng là tham khảo. Hãy tư vấn dược sĩ/bác sĩ trước khi dùng.</strong></p>
      </div>

      <!-- Home remedies -->
      <div style="background: #F3E5F5; padding: 12px; border-radius: 8px; margin-bottom: 16px; border-left: 4px solid #9C27B0;">
        <strong style="color: #6A1B9A;">🏠 Điều trị tại nhà:</strong>
        <ul style="margin: 8px 0; padding-left: 20px;">
          ${homeRemedies.map(r => `<li>${escapeHtml(r)}</li>`).join('')}
        </ul>
      </div>

      <!-- How to use -->
      <div style="background: white; padding: 12px; border-radius: 8px; margin-bottom: 16px; border: 1px solid #e0e0e0;">
        <strong style="color: #1565C0;">📋 Hướng dẫn điều trị:</strong>
        <p style="margin-top: 8px; line-height: 1.6; white-space: pre-wrap;">${escapeHtml(howToUse)}</p>
      </div>

      <!-- When to see doctor -->
      <div style="background: #FFF3E0; padding: 12px; border-radius: 8px; margin-bottom: 16px; border-left: 4px solid #FF9800;">
        <strong style="color: #E65100;">👨‍⚕️ Khi nào gặp bác sĩ:</strong>
        <ul style="margin: 8px 0; padding-left: 20px;">
          ${whenToSeeDoctor.map(w => `<li>${escapeHtml(w)}</li>`).join('')}
        </ul>
      </div>

      <!-- Prevention & Lifestyle -->
      <div style="display: grid; grid-template-columns: 1fr 1fr; gap: 12px; margin-bottom: 16px;">
        <!-- Diet -->
        <div style="background: #E8F5E9; padding: 12px; border-radius: 8px; border-left: 4px solid #4CAF50;">
          <strong style="color: #2E7D32;">🍎 Dinh dưỡng:</strong>
          <ul style="margin: 8px 0; padding-left: 20px; font-size: 14px;">
            ${diet.map(d => `<li>${escapeHtml(d)}</li>`).join('')}
          </ul>
        </div>

        <!-- Lifestyle -->
        <div style="background: #E0F2F1; padding: 12px; border-radius: 8px; border-left: 4px solid #009688;">
          <strong style="color: #00695C;">🧘 Lối sống:</strong>
          <ul style="margin: 8px 0; padding-left: 20px; font-size: 14px;">
            ${lifestyle.map(l => `<li>${escapeHtml(l)}</li>`).join('')}
          </ul>
        </div>
      </div>

      <!-- Prevention -->
      <div style="background: #E1F5FE; padding: 12px; border-radius: 8px; margin-bottom: 16px; border-left: 4px solid #03A9F4;">
        <strong style="color: #0277BD;">🛡️ Phòng tránh:</strong>
        <ul style="margin: 8px 0; padding-left: 20px;">
          ${prevention.map(p => `<li>${escapeHtml(p)}</li>`).join('')}
        </ul>
      </div>

      <!-- Related tests -->
      ${relatedTests.length > 0 ? `
        <div style="background: #F5F5F5; padding: 12px; border-radius: 8px; margin-bottom: 16px; border-left: 4px solid #757575;">
          <strong style="color: #424242;">🔬 Xét nghiệm liên quan:</strong>
          <ul style="margin: 8px 0; padding-left: 20px;">
            ${relatedTests.map(t => `<li>${escapeHtml(t)}</li>`).join('')}
          </ul>
        </div>
      ` : ''}

      <!-- Pro insights -->
      ${proInsights ? `
        <div style="background: #F9F9F9; padding: 12px; border-radius: 8px; margin-bottom: 16px; border-left: 4px solid #616161;">
          <strong style="color: #424242;">📚 Thông tin chuyên sâu:</strong>
          <p style="margin-top: 8px; line-height: 1.6; white-space: pre-wrap; font-size: 14px;">${escapeHtml(proInsights)}</p>
        </div>
      ` : ''}

      <!-- Safety notes -->
      ${safetyNotes ? `
        <div style="background: #FFEBEE; padding: 12px; border-radius: 8px; margin-bottom: 16px; border-left: 4px solid #C62828;">
          <strong style="color: #B71C1C;">⚠️ Cảnh báo an toàn:</strong>
          <p style="margin-top: 8px; line-height: 1.6; white-space: pre-wrap; font-size: 14px;">${escapeHtml(safetyNotes)}</p>
        </div>
      ` : ''}

      <!-- Disclaimer -->
      <div style="background: #FFF9C4; padding: 12px; border-radius: 8px; margin-bottom: 16px; border-left: 4px solid #F57F17;">
        <strong style="color: #F57F17;">⚠️ TUYÊN BỐ MIỄN TRỪ:</strong>
        <p style="margin-top: 8px; font-size: 12px; line-height: 1.6;">
          ✓ Thông tin này CHỈ MANG TÍNH THAM KHẢO<br>
          ✓ KHÔNG phải chẩn đoán y khoa chính thức<br>
          ✓ Hãy gặp bác sĩ để được chẩn đoán & điều trị chính xác<br>
          ✓ Trong trường hợp cấp cứu, gọi 115 ngay lập tức
        </p>
      </div>
    </div>
  `;
}

function escapeHtml(text) {
  if (!text) return '';
  const map = {
    '&': '&amp;',
    '<': '&lt;',
    '>': '&gt;',
    '"': '&quot;',
    "'": '&#039;',
  };
  return String(text).replace(/[&<>"']/g, (m) => map[m]);
}

// Export for use
if (typeof module !== 'undefined' && module.exports) {
  module.exports = { renderHealthResult };
}

/**
 * Render health mode UI integrated into the result sheet
 * This function updates the result sheet DOM elements to show health-specific fields
 */
function renderHealthModeUI(activeItem, fallbackResult) {
  // Update standard fields
  if (activeItem.mainDiagnosis) {
    els.resObjectName.textContent = activeItem.mainDiagnosis;
  }
  
  // Update summary with severity level
  if (activeItem.severityLevel) {
    const severityLabels = {
      mild: '🟢 Nhẹ',
      moderate: '🟡 Trung bình',
      severe: '🟠 Nặng',
      emergency: '🔴 KHẨN CẤP',
    };
    const severityLabel = severityLabels[activeItem.severityLevel] || '⚫ Chưa xác định';
    els.resSummary.textContent = `${severityLabel} — ${activeItem.category || 'Chẩn đoán y tế'}`;
  }

  // Show emergency warning if needed
  if (activeItem.emergencyWarning) {
    const emergencyDiv = document.createElement('div');
    emergencyDiv.style.cssText = 'background: #F44336; color: white; padding: 16px; border-radius: 8px; margin-bottom: 16px; border-left: 4px solid #C62828;';
    emergencyDiv.innerHTML = `
      <strong style="font-size: 18px;">🚨 CẢNH BÁO KHẨN CẤP 🚨</strong>
      <p style="margin: 8px 0 0 0; font-size: 14px;">${escapeHtml(activeItem.emergencyReason || 'Cần can thiệp y tế ngay lập tức!')}</p>
      <p style="margin: 8px 0 0 0; font-weight: bold;">GỌI CẤP CỨU: 115</p>
    `;
    els.resultContent.insertBefore(emergencyDiv, els.resultContent.firstChild);
  }

  // Symptoms
  if (activeItem.symptoms && activeItem.symptoms.length > 0) {
    els.resUses.innerHTML = '';
    for (const symptom of activeItem.symptoms) {
      const li = document.createElement('li');
      li.textContent = `📌 ${symptom}`;
      els.resUses.appendChild(li);
    }
  }

  // Show possible diseases in a custom section
  if (activeItem.possibleDiseases && activeItem.possibleDiseases.length > 0) {
    if (els.formulasBlock) {
      els.formulasBlock.classList.remove('hidden');
      els.formulasBlock.querySelector('h4').textContent = '🔍 Chẩn đoán khả năng';
      els.resFormulas.innerHTML = '';
      for (const disease of activeItem.possibleDiseases) {
        const span = document.createElement('span');
        span.className = 'formula-chip';
        span.textContent = disease;
        els.resFormulas.appendChild(span);
      }
    }
  }

  // Suggested medications
  if (activeItem.suggestedMedications && activeItem.suggestedMedications.length > 0) {
    if (els.suggestedDishesBlock) {
      els.suggestedDishesBlock.classList.remove('hidden');
      els.suggestedDishesBlock.querySelector('h4').textContent = '💊 Thuốc gợi ý';
      els.resSuggestedDishes.innerHTML = '';
      for (const med of activeItem.suggestedMedications) {
        const li = document.createElement('li');
        li.textContent = med;
        els.resSuggestedDishes.appendChild(li);
      }
    }
  }

  // Home remedies
  if (activeItem.homeRemedies && activeItem.homeRemedies.length > 0) {
    if (els.stepsBlock) {
      els.stepsBlock.classList.remove('hidden');
      els.stepsBlock.querySelector('h4').textContent = '🏠 Điều trị tại nhà';
      els.resStepsList.innerHTML = '';
      for (const remedy of activeItem.homeRemedies) {
        const li = document.createElement('li');
        li.className = 'solution-step-item';
        const titleDiv = document.createElement('div');
        titleDiv.className = 'solution-step-title';
        titleDiv.textContent = remedy;
        li.appendChild(titleDiv);
        els.resStepsList.appendChild(li);
      }
    }
  }

  // When to see doctor
  if (activeItem.whenToSeeDoctor && activeItem.whenToSeeDoctor.length > 0) {
    const doctorDiv = document.createElement('div');
    doctorDiv.className = 'info-block';
    doctorDiv.style.cssText = 'background: #FFF3E0; padding: 12px; border-radius: 8px; border-left: 4px solid #FF9800; margin-bottom: 16px;';
    
    const h4 = document.createElement('h4');
    h4.style.color = '#E65100';
    h4.textContent = '👨‍⚕️ Khi nào gặp bác sĩ:';
    doctorDiv.appendChild(h4);
    
    const ul = document.createElement('ul');
    for (const item of activeItem.whenToSeeDoctor) {
      const li = document.createElement('li');
      li.textContent = item;
      ul.appendChild(li);
    }
    doctorDiv.appendChild(ul);
    els.resultContent.appendChild(doctorDiv);
  }

  // Health-specific safety notes
  if (activeItem.safetyNotes && els.safetyBlock) {
    els.safetyBlock.classList.remove('hidden');
    els.resSafety.textContent = `⚠️ ${activeItem.safetyNotes}`;
  }

  // Health disclaimer
  if (els.tipBlock) {
    els.tipBlock.classList.remove('hidden');
    els.tipBlock.className = 'alert alert-warning';
    els.resTip.textContent = 'Thông tin này CHỈ MANG TÍNH THAM KHẢO. Hãy gặp bác sĩ để được chẩn đoán và điều trị chính xác.';
  }
}

