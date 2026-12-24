<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- byte-order-mark="yes" with UTF-16BE and the json method: a byte order
     mark as the parameter asks; Saxon writes none (Saxon difference:
     html-utf16-bom) -->
<xsl:output method="json" encoding="UTF-16BE" byte-order-mark="yes"/>
<xsl:template match="/"><xsl:sequence select="map{&apos;a&apos;: 1}"/></xsl:template>
</xsl:stylesheet>
