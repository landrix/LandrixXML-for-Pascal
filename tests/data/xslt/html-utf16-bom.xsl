<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- byte-order-mark="yes" with UTF-16LE and the html method: a byte order
     mark as the parameter asks (Serialization 3.1 section 7.4.11); Saxon
     writes none with the html method (Saxon difference: html-utf16-bom) -->
<xsl:output method="html" encoding="UTF-16LE" byte-order-mark="yes"/>
<xsl:template match="/"><p>x</p></xsl:template>
</xsl:stylesheet>
