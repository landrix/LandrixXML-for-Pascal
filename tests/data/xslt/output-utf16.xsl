<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- encoding UTF-16: big endian with a byte order mark, a character
     outside the BMP as a surrogate pair -->
<xsl:output encoding="UTF-16"/>
<xsl:template match="/"><a>&#xE9;&#x10000;</a></xsl:template>
</xsl:stylesheet>
