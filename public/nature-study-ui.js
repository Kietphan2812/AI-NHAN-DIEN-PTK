/**
 * Enhanced UI Display for Nature Mode & Study Mode
 * Renders beautiful, detailed, mobile-friendly output
 */

/**
 * Render Nature Mode Result - Shows detailed plant/food info with toxicity, medicinal uses, dishes
 */
function renderNatureResult(result, container) {
  if (!result || !result.items || result.items.length === 0) {
    container.innerHTML = '<div class="text-center text-gray-400 py-4">Không phát hiện cây/thực phẩm nào</div>';
    return;
  }

  let html = '';

  // Header with domain + summary
  html += `
    <div class="mb-6 p-4 bg-gradient-to-r from-green-50 to-emerald-50 rounded-lg border-l-4 border-green-500">
      <div class="text-sm font-semibold text-green-700 mb-1">🌿 ${result.detectedDomain || 'Thực vật & Thực phẩm'}</div>
      <div class="text-gray-800 font-medium">${result.summary || 'Phân tích thực vật'}</div>
      ${result.followUpTip ? `<div class="text-sm text-gray-600 mt-2">💡 ${result.followUpTip}</div>` : ''}
    </div>
  `;

  // Loop through each item
  result.items.forEach((item, idx) => {
    const index = idx + 1;
    const isSafe = item.edibilityStatus === 'safe';
    const isCaution = item.edibilityStatus === 'caution';
    const isToxic = item.edibilityStatus === 'toxic';
    const isDeadly = item.edibilityStatus === 'deadly';
    
    const toxicityColor = isDeadly ? 'red' : isToxic ? 'orange' : isCaution ? 'amber' : 'green';
    const toxicityBg = isDeadly ? 'bg-red-100' : isToxic ? 'bg-orange-100' : isCaution ? 'bg-amber-100' : 'bg-green-100';
    const toxicityBorder = isDeadly ? 'border-red-300' : isToxic ? 'border-orange-300' : isCaution ? 'border-amber-300' : 'border-green-300';

    html += `
      <div class="mb-6 p-4 border-2 ${toxicityBorder} ${toxicityBg} rounded-xl">
        <!-- Item Header -->
        <div class="flex items-start justify-between mb-3">
          <div>
            <span class="inline-block px-2 py-1 bg-blue-600 text-white text-xs font-bold rounded mr-2">#${index}</span>
            <span class="font-bold text-lg text-gray-900">${item.objectName || 'Chưa xác định'}</span>
          </div>
          <span class="text-xs font-semibold px-2 py-1 rounded-full whitespace-nowrap
            ${isSafe ? 'bg-green-200 text-green-800' : ''}
            ${isCaution ? 'bg-amber-200 text-amber-800' : ''}
            ${isToxic ? 'bg-orange-200 text-orange-800' : ''}
            ${isDeadly ? 'bg-red-200 text-red-800' : ''}
          ">
            ${item.edibilityStatus === 'safe' ? '✅ An toàn' : ''}
            ${item.edibilityStatus === 'caution' ? '⚠️ Cần sơ chế' : ''}
            ${item.edibilityStatus === 'toxic' ? '☠️ Độc' : ''}
            ${item.edibilityStatus === 'deadly' ? '🔴 CHẾT NGƯỜI' : ''}
          </span>
        </div>

        <!-- Category & Confidence -->
        <div class="mb-3 text-sm text-gray-700">
          <div><strong>Danh mục:</strong> ${item.category || 'N/A'}</div>
          <div><strong>Độ chính xác:</strong> ${item.confidenceScore || 85}%</div>
        </div>

        <!-- Toxicity Info -->
        <div class="mb-4 p-3 bg-white rounded-lg border border-gray-200">
          <div class="font-semibold text-gray-900 mb-2">🧪 Thông tin độc tính</div>
          <div class="grid grid-cols-2 gap-3 text-sm">
            <div>
              <div class="text-gray-600">Mức độ độc</div>
              <div class="text-lg font-bold text-gray-900">${item.toxicityPercent || 0}%</div>
            </div>
            ${item.toxinName ? `<div>
              <div class="text-gray-600">Hoạt chất</div>
              <div class="font-semibold text-gray-900">${item.toxinName}</div>
            </div>` : ''}
          </div>
        </div>

        <!-- Short Use -->
        <div class="mb-4 p-3 bg-blue-50 rounded-lg border border-blue-200">
          <div class="text-sm"><strong>📝 Tóm tắt:</strong> ${item.shortUse || 'N/A'}</div>
        </div>

        <!-- Active Compounds -->
        ${item.activeCompounds ? `
          <div class="mb-4 p-3 bg-purple-50 rounded-lg border border-purple-200">
            <div class="font-semibold text-gray-900 mb-2">🧬 Hoạt chất chính</div>
            <div class="text-sm text-gray-800">${item.activeCompounds}</div>
          </div>
        ` : ''}

        <!-- Uses -->
        ${item.uses && item.uses.length > 0 ? `
          <div class="mb-4 p-3 bg-cyan-50 rounded-lg border border-cyan-200">
            <div class="font-semibold text-gray-900 mb-2">💡 Công dụng & Lợi ích</div>
            <ul class="text-sm text-gray-800 space-y-1">
              ${item.uses.map(u => `<li>• ${u}</li>`).join('')}
            </ul>
          </div>
        ` : ''}

        <!-- Medicinal Info -->
        ${item.medicinal ? `
          <div class="mb-4 p-3 bg-yellow-50 rounded-lg border border-yellow-200">
            <div class="font-semibold text-gray-900 mb-2">💊 Dùng làm thuốc</div>
            ${item.partsUsed ? `<div class="mb-2 text-sm"><strong>Bộ phận dùng:</strong> ${item.partsUsed}</div>` : ''}
            ${item.treatsDiseases && item.treatsDiseases.length > 0 ? `
              <div class="text-sm">
                <strong>Chữa bệnh:</strong>
                <ul class="mt-1 space-y-1">
                  ${item.treatsDiseases.map(d => `<li>✓ ${d}</li>`).join('')}
                </ul>
              </div>
            ` : ''}
          </div>
        ` : ''}

        <!-- How to Use / Recipes -->
        ${item.howToUse ? `
          <div class="mb-4 p-3 bg-indigo-50 rounded-lg border border-indigo-200">
            <div class="font-semibold text-gray-900 mb-2">👨‍🍳 Cách sơ chế & chế biến</div>
            <div class="text-sm text-gray-800 whitespace-pre-wrap">${item.howToUse}</div>
          </div>
        ` : ''}

        <!-- Suggested Dishes -->
        ${item.suggestedDishes && item.suggestedDishes.length > 0 ? `
          <div class="mb-4 p-3 bg-pink-50 rounded-lg border border-pink-200">
            <div class="font-semibold text-gray-900 mb-2">🍽️ Món ăn gợi ý</div>
            <ul class="text-sm text-gray-800 space-y-1">
              ${item.suggestedDishes.map(d => `<li>🍲 ${d}</li>`).join('')}
            </ul>
          </div>
        ` : ''}

        <!-- Pro Insights -->
        ${item.proInsights ? `
          <div class="mb-4 p-3 bg-lime-50 rounded-lg border border-lime-200">
            <div class="font-semibold text-gray-900 mb-2">🔬 Thông tin chuyên sâu</div>
            <div class="text-sm text-gray-800">${item.proInsights}</div>
          </div>
        ` : ''}

        <!-- Safety Notes / Warnings -->
        ${item.safetyNotes ? `
          <div class="p-3 ${isDeadly ? 'bg-red-100 border-2 border-red-500' : 'bg-yellow-50'} rounded-lg border ${isDeadly ? '' : 'border-yellow-200'}">
            <div class="font-semibold ${isDeadly ? 'text-red-900' : 'text-yellow-900'} mb-2">⚠️ ${isDeadly ? 'CẢNH BÁO NGUY HIỂM' : 'Lưu ý an toàn'}</div>
            <div class="text-sm ${isDeadly ? 'text-red-800' : 'text-yellow-800'}">${item.safetyNotes}</div>
          </div>
        ` : ''}
      </div>
    `;
  });

  container.innerHTML = html;
}

/**
 * Render Study Mode Result - Shows graded questions with detailed solutions
 */
function renderStudyResult(result, container) {
  if (!result || !result.items || result.items.length === 0) {
    container.innerHTML = '<div class="text-center text-gray-400 py-4">Không phát hiện câu hỏi nào</div>';
    return;
  }

  let html = '';

  // Header with summary
  html += `
    <div class="mb-6 p-4 bg-gradient-to-r from-blue-50 to-indigo-50 rounded-lg border-l-4 border-blue-500">
      <div class="text-sm font-semibold text-blue-700 mb-1">📚 ${result.detectedDomain || 'Học tập & Giải bài'}</div>
      <div class="text-gray-800 font-medium">${result.summary || 'Chấm bài tập'}</div>
      ${result.followUpTip ? `<div class="text-sm text-gray-600 mt-2">💡 ${result.followUpTip}</div>` : ''}
    </div>
  `;

  // Score Summary
  const correctCount = result.items.filter(i => i.gradeStatus === 'correct').length;
  const wrongCount = result.items.filter(i => i.gradeStatus === 'wrong').length;
  const solvedCount = result.items.filter(i => i.gradeStatus === 'solved').length;
  const totalGraded = correctCount + wrongCount;
  const scorePercentage = totalGraded > 0 ? Math.round((correctCount / totalGraded) * 100) : 0;

  html += `
    <div class="mb-6 p-4 bg-gradient-to-r from-cyan-50 to-blue-50 rounded-lg border border-blue-300">
      <div class="text-center">
        <div class="text-4xl font-bold text-blue-600 mb-2">${scorePercentage}%</div>
        <div class="text-sm text-gray-700 mb-3">
          <span class="font-semibold text-green-600">✅ ${correctCount}</span> / 
          <span class="font-semibold text-red-600">❌ ${wrongCount}</span> / 
          <span class="font-semibold text-gray-600">⏳ ${solvedCount}</span>
        </div>
        <div class="text-xs text-gray-600">
          ${scorePercentage >= 80 ? '⭐ Xuất sắc!' : scorePercentage >= 60 ? '👍 Khá tốt!' : '📚 Cần cố gắng thêm!'}
        </div>
      </div>
    </div>
  `;

  // Loop through each question
  result.items.forEach((item, idx) => {
    const index = idx + 1;
    const isCorrect = item.gradeStatus === 'correct';
    const isWrong = item.gradeStatus === 'wrong';
    const isSolved = item.gradeStatus === 'solved';
    
    const statusColor = isCorrect ? 'green' : isWrong ? 'red' : isSolved ? 'gray' : 'blue';
    const statusBg = isCorrect ? 'bg-green-100' : isWrong ? 'bg-red-100' : isSolved ? 'bg-gray-100' : 'bg-blue-100';
    const statusBorder = isCorrect ? 'border-green-300' : isWrong ? 'border-red-300' : isSolved ? 'border-gray-300' : 'border-blue-300';

    html += `
      <div class="mb-6 p-4 border-2 ${statusBorder} ${statusBg} rounded-xl">
        <!-- Question Header -->
        <div class="flex items-center justify-between mb-3">
          <div>
            <span class="inline-block px-2 py-1 ${
              isCorrect ? 'bg-green-600' : isWrong ? 'bg-red-600' : isSolved ? 'bg-gray-600' : 'bg-blue-600'
            } text-white text-xs font-bold rounded mr-2">#${index}</span>
            <span class="font-bold text-lg text-gray-900">${item.questionLabel || `Câu ${index}`}</span>
          </div>
          <span class="text-xl ${isCorrect ? '✅' : isWrong ? '❌' : isSolved ? '⏳' : ''}"></span>
        </div>

        <!-- Category & Confidence -->
        <div class="mb-3 text-sm text-gray-700">
          <div><strong>Môn:</strong> ${item.category || 'N/A'}</div>
          <div><strong>Độ chính xác:</strong> ${item.confidenceScore || 90}%</div>
        </div>

        <!-- Extracted Text / Question -->
        ${item.extractedText ? `
          <div class="mb-3 p-3 bg-white rounded-lg border border-gray-200">
            <div class="text-xs font-semibold text-gray-600 mb-1">📋 ĐỀ BÀI</div>
            <div class="text-sm text-gray-800 font-mono">${item.extractedText}</div>
          </div>
        ` : ''}

        <!-- Student Answer vs Correct Answer -->
        <div class="mb-4 grid grid-cols-1 md:grid-cols-2 gap-3">
          <!-- Student Answer -->
          <div class="p-3 bg-white rounded-lg border border-gray-200">
            <div class="text-xs font-semibold text-gray-600 mb-1">👤 Đáp án của em</div>
            <div class="text-sm font-semibold text-gray-900 ${!item.studentAnswer ? 'text-gray-400' : ''}">
              ${item.studentAnswer || '(chưa làm)'}
            </div>
          </div>
          
          <!-- Correct Answer -->
          <div class="p-3 bg-green-50 rounded-lg border border-green-300">
            <div class="text-xs font-semibold text-green-700 mb-1">✅ Đáp án đúng</div>
            <div class="text-sm font-semibold text-green-900">${item.correctAnswer || 'N/A'}</div>
          </div>
        </div>

        <!-- Wrong Reason / Explanation -->
        ${item.wrongReason ? `
          <div class="mb-4 p-3 ${isWrong ? 'bg-red-50 border-red-300' : 'bg-blue-50 border-blue-300'} rounded-lg border">
            <div class="font-semibold ${isWrong ? 'text-red-900' : 'text-blue-900'} mb-2">
              ${isWrong ? '❌ Sai ở đâu?' : '💡 Lý do đúng'}
            </div>
            <div class="text-sm ${isWrong ? 'text-red-800' : 'text-blue-800'}">${item.wrongReason}</div>
          </div>
        ` : ''}

        <!-- Formulas -->
        ${item.formulas && item.formulas.length > 0 ? `
          <div class="mb-4 p-3 bg-purple-50 rounded-lg border border-purple-200">
            <div class="font-semibold text-purple-900 mb-2">🧮 Công thức</div>
            <div class="text-sm text-purple-800 font-mono space-y-1">
              ${item.formulas.map(f => `<div>• ${f}</div>`).join('')}
            </div>
          </div>
        ` : ''}

        <!-- Solution Steps -->
        ${item.solutionSteps && item.solutionSteps.length > 0 ? `
          <div class="mb-4 p-3 bg-indigo-50 rounded-lg border border-indigo-200">
            <div class="font-semibold text-indigo-900 mb-3">📝 Giải chi tiết</div>
            <div class="space-y-2">
              ${item.solutionSteps.map((step, i) => `
                <div class="bg-white p-2 rounded border-l-4 border-indigo-500">
                  <div class="text-sm font-semibold text-indigo-900">${step.title}</div>
                  <div class="text-sm text-indigo-800 mt-1">${step.detail}</div>
                </div>
              `).join('')}
            </div>
          </div>
        ` : ''}

        <!-- How To Use (Full Solution) -->
        ${item.howToUse ? `
          <div class="mb-4 p-3 bg-cyan-50 rounded-lg border border-cyan-200">
            <div class="font-semibold text-cyan-900 mb-2">🎯 Lời giải hoàn chỉnh</div>
            <div class="text-sm text-cyan-900 whitespace-pre-wrap">${item.howToUse}</div>
          </div>
        ` : ''}

        <!-- Pro Insights -->
        ${item.proInsights ? `
          <div class="mb-4 p-3 bg-lime-50 rounded-lg border border-lime-200">
            <div class="font-semibold text-lime-900 mb-2">🔬 Kiến thức & Quy tắc</div>
            <div class="text-sm text-lime-800">${item.proInsights}</div>
          </div>
        ` : ''}

        <!-- Safety Notes / Common Mistakes -->
        ${item.safetyNotes ? `
          <div class="p-3 bg-yellow-50 rounded-lg border border-yellow-200">
            <div class="font-semibold text-yellow-900 mb-2">⚠️ Lưu ý & Bẫy sai thường gặp</div>
            <div class="text-sm text-yellow-800">${item.safetyNotes}</div>
          </div>
        ` : ''}
      </div>
    `;
  });

  container.innerHTML = html;
}

/**
 * Export functions for use in app.js
 */
if (typeof module !== 'undefined' && module.exports) {
  module.exports = { renderNatureResult, renderStudyResult };
}
