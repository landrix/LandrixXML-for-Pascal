<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- byte-order-mark="yes" with UTF-16LE and the adaptive method: a byte order
     mark as the parameter asks; Saxon writes none (Saxon difference:
     html-utf16-bom) -->
<xsl:output method="adaptive" encoding="UTF-16LE" byte-order-mark="yes"/>
<xsl:template match="/"><xsl:sequence select="1, &apos;x&apos;"/></xsl:template>
</xsl:stylesheet>
