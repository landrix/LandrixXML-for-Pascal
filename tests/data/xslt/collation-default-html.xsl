<?xml version="1.0" encoding="UTF-8"?>
<!-- default-collation html-ascii-case-insensitive: XPath, functions and
     function items, xsl:key, xsl:sort (without case-order),
     xsl:for-each-group, xsl:merge, xsl:evaluate; not use-when -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:map="http://www.w3.org/2005/xpath-functions/map" xmlns:array="http://www.w3.org/2005/xpath-functions/array" xmlns:f="f" exclude-result-prefixes="#all"
 default-collation="http://nope http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive http://www.w3.org/2005/xpath-functions/collation/codepoint">
<xsl:output indent="yes" omit-xml-declaration="yes"/>
<xsl:key name="k" match="i" use="@v"/>
<xsl:key name="kc" match="i" use="@v" collation="http://www.w3.org/2005/xpath-functions/collation/codepoint"/>
<xsl:key name="kk" match="i" use="@v,@v" composite="yes"/>
<xsl:key name="kd" match="i" use="@v" collation="html-ascii-case-insensitive" xml:base="http://www.w3.org/2005/xpath-functions/collation/"/>
<xsl:function name="f:u"><xsl:sequence select="'A'='a'"/></xsl:function>
<xsl:variable name="d"><i v="b"/><i v="B"/><i v="a"/><i v="C"/><i v="A"/></xsl:variable>
<xsl:param name="g" select="'A'='a'"/>
<xsl:accumulator name="ac" initial-value="'A'='a'"><xsl:accumulator-rule match="zzz" select="$value"/></xsl:accumulator>
<xsl:template match="/">
<r>
<e n="eq"><xsl:value-of select="'A' eq 'a', 'A'='a', 'A'!='a', 'A' lt 'a', 'A' lt '_', ('A','B')='b', xs:anyURI('A') eq 'a', @x='a'"/></e>
<e n="untyped"><xsl:value-of select="$d/i[@v='a']/@v, $d/i[1]/@v=$d/i[2]/@v, $d/i/@v=$d/i[2]/@v"/></e>
<e n="fn"><xsl:value-of select="contains('ABC','b'), starts-with('ABC','a'), ends-with('ABC','c'), substring-before('ABC','b'), substring-after('ABC','b'), compare('A','a'), index-of(('A','a'),'a'), deep-equal('A','a'), codepoint-equal('A','a')"/></e>
<e n="fn2"><xsl:value-of select="distinct-values(('A','a','b')), min(('b','A','a')), max(('B','b')), sort(('b','A','a','B')), contains-token('X Y','x'), default-collation()"/></e>
<e n="emptycoll"><xsl:value-of select="deep-equal('A','a',()), sort(('b','A','a'),()), sort(('b','B','A'),(),function($x){$x})"/></e>
<e n="hof"><xsl:value-of select="contains#2('A','a'), sort#1(('b','A','a')), default-collation#0(), function-lookup(QName('http://www.w3.org/2005/xpath-functions','contains'),2)('A','a'), (let $f := compare('A',?) return $f('a')), for-each-pair(('A'),('a'),deep-equal#2)"/></e>
<e n="map"><xsl:value-of select="map:contains(map{'A':1},'a'), map{'A':1}?a, count(map:merge((map{'A':1},map{'a':2}))), serialize(array:sort(['b','A','a']),map{'method':'adaptive'})"/></e>
<e n="tokenize"><xsl:value-of select="matches('A','a'), tokenize('xAx','a'), translate('A','a','b'), replace('A','a','b')"/></e>
<e n="keys"><xsl:value-of select="count(key('k','a',$d)), count(key('kc','a',$d)), count(key('kk',('a','A'),$d)), count(key('kd','a',$d))"/></e>
<e n="sort"><xsl:for-each select="$d/i"><xsl:sort select="@v"/><xsl:value-of select="@v"/></xsl:for-each></e>
<e n="sortupper"><xsl:for-each select="$d/i"><xsl:sort select="@v" case-order="upper-first"/><xsl:value-of select="@v"/></xsl:for-each></e>
<e n="sortcp"><xsl:for-each select="$d/i"><xsl:sort select="@v" collation="http://www.w3.org/2005/xpath-functions/collation/codepoint"/><xsl:value-of select="@v"/></xsl:for-each></e>
<e n="group"><xsl:for-each-group select="$d/i" group-by="@v"><xsl:value-of select="current-grouping-key(), count(current-group()),''"/></xsl:for-each-group></e>
<e n="groupadj"><xsl:for-each-group select="$d/i" group-adjacent="@v"><xsl:value-of select="current-grouping-key(), count(current-group()),''"/></xsl:for-each-group></e>
<e n="groupcp"><xsl:for-each-group select="$d/i" group-by="@v" collation="http://www.w3.org/2005/xpath-functions/collation/codepoint"><xsl:value-of select="current-grouping-key(), count(current-group()),''"/></xsl:for-each-group></e>
<e n="groupcomp"><xsl:for-each-group select="$d/i" group-by="@v,1" composite="yes"><xsl:value-of select="current-grouping-key(), count(current-group()),''"/></xsl:for-each-group></e>
<e n="merge"><xsl:merge><xsl:merge-source name="a" select="'a','b'" ><xsl:merge-key select="."/></xsl:merge-source><xsl:merge-source name="b" select="'A','C'" ><xsl:merge-key select="."/></xsl:merge-source><xsl:merge-action>[<xsl:value-of select="current-merge-key(), current-merge-group()"/>]</xsl:merge-action></xsl:merge></e>
<e n="switch"><xsl:choose><xsl:when test="'A'='a'">yes</xsl:when><xsl:otherwise>no</xsl:otherwise></xsl:choose></e>
<e n="func"><xsl:value-of select="f:u(), $g"/></e>
<e n="avt" x="{'A'='a'}"/>
<e n="eval"><xsl:evaluate xpath="'''A''=''a'''"/></e>
<e n="inner" xsl:default-collation="http://www.w3.org/2005/xpath-functions/collation/codepoint"><xsl:value-of select="'A'='a', default-collation()"/><xsl:evaluate xpath="'''A''=''a'''"/></e>
<e n="pattern"><xsl:apply-templates select="$d/i" mode="p"/></e>
<e n="perform"><xsl:variable name="s" as="xs:string*"><xsl:perform-sort select="'b','A','a','B'"><xsl:sort/></xsl:perform-sort></xsl:variable><xsl:value-of select="$s"/></e>
<e n="docsort"><xsl:value-of select="('a','B') = 'b', ('a' = ('x','A'))"/></e>
<e n="same"><xsl:value-of select="count(distinct-values(('A','a',xs:untypedAtomic('a'))))"/></e>
<e n="varkept"><xsl:variable name="v" select="'adele'"/><xsl:value-of select="$v eq 'ADELE', $v lt 'B', $v"/></e>
<e n="usewhen" xsl:use-when="'A'='a'"/>
<e n="usewhencp" use-when="1" xsl:use-when="default-collation()='http://www.w3.org/2005/xpath-functions/collation/codepoint'"/>
</r>
</xsl:template>
<xsl:template match="i[@v='a']" mode="p">(<xsl:value-of select="@v"/>)</xsl:template>
<xsl:template match="i" mode="p">.</xsl:template>
</xsl:stylesheet>
