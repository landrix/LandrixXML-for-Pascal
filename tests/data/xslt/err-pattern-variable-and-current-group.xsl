<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- a dynamic call of a variable named current-group does not hide a later
     call of current-group(): XTSE1060 -->
<xsl:template match="a[function($current-group) { $current-group() }(true#0) and current-group()]"><x/></xsl:template>
</xsl:stylesheet>
