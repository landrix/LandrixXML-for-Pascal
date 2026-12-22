<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- encoding UTF-16 with byte-order-mark="no": no byte order mark; the
     text method -->
<xsl:output encoding="utf-16" byte-order-mark="no" method="text"/>
<xsl:template match="/"><a>x&#x10000;</a></xsl:template>
</xsl:stylesheet>
