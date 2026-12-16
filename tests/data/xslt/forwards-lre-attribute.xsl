<xsl:stylesheet version="4.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- forwards compatible processing: an xsl: attribute a literal result
     element does not have is ignored, also its value -->
<xsl:template match="/"><e><a xsl:input-type-annotations="preserve"/><b xsl:foo="1"/></e></xsl:template>
</xsl:stylesheet>
