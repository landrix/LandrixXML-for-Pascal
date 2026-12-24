<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- byte-order-mark="yes" with UTF-16BE and the html method: a byte order
     mark as the parameter asks; Saxon writes none (Saxon difference:
     html-utf16-bom) -->
<xsl:output method="html" encoding="UTF-16BE" byte-order-mark="yes"/>
<xsl:template match="/"><p>x</p></xsl:template>
</xsl:stylesheet>
