<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- a C1 control (a Windows-1252 dash read as ISO-8859-1) in HTML 4 -->
<xsl:output method="html" version="4.0"/>
<xsl:template match="/"><html><body><p>a &#150; b</p></body></html></xsl:template>
</xsl:stylesheet>
